use std::sync::{Arc, Mutex};
use std::time::Duration;

use axum::body::Body;
use axum::http::{HeaderMap, Request, StatusCode};
use axum::routing::post;
use backend::llm::{
    GeminiStructuredClient, LlmClientError, LlmFuture, LlmPlannerClient, LlmPlanningPrompt,
    OpenAiStructuredClient, itinerary_selection_json_schema,
};
use http_body_util::BodyExt;
use serde_json::{Value, json};
use tokio::net::TcpListener;
use tower::ServiceExt;

async fn setup_test_pool() -> sqlx::PgPool {
    backend::connect_and_migrate(5)
        .await
        .expect("connect to PostgreSQL + PostGIS and run migrations")
}

async fn post_generate(app: axum::Router, payload: Value) -> (StatusCode, Value) {
    let response = app
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/api/itineraries/generate")
                .header("content-type", "application/json")
                .body(Body::from(payload.to_string()))
                .expect("build request"),
        )
        .await
        .expect("execute request");

    let status = response.status();
    let bytes = response
        .into_body()
        .collect()
        .await
        .expect("read body")
        .to_bytes();
    let body: Value = serde_json::from_slice(&bytes).expect("parse JSON");
    (status, body)
}

struct ScriptedLlmClient {
    responses: Mutex<Vec<Result<String, LlmClientError>>>,
    captured_prompts: Mutex<Vec<LlmPlanningPrompt>>,
}

impl ScriptedLlmClient {
    fn new(responses: Vec<Result<String, LlmClientError>>) -> Self {
        Self {
            responses: Mutex::new(responses),
            captured_prompts: Mutex::new(Vec::new()),
        }
    }

    fn prompts(&self) -> Vec<LlmPlanningPrompt> {
        self.captured_prompts.lock().expect("lock prompts").clone()
    }
}

impl LlmPlannerClient for ScriptedLlmClient {
    fn provider_name(&self) -> &str {
        "scripted-mock"
    }

    fn plan_itinerary<'a>(&'a self, prompt: &'a LlmPlanningPrompt) -> LlmFuture<'a> {
        self.captured_prompts
            .lock()
            .expect("lock prompts")
            .push(prompt.clone());
        let next = {
            let mut guard = self.responses.lock().expect("lock responses");
            if guard.is_empty() {
                Err(LlmClientError::InvalidResponse(
                    "no more scripted responses".to_string(),
                ))
            } else {
                guard.remove(0)
            }
        };
        Box::pin(async move { next })
    }
}

#[tokio::test]
async fn slice_1_valid_structured_llm_selection_is_hydrated_from_db_and_recomputes_costs() {
    let pool = setup_test_pool().await;

    let scripted_json = json!({
        "days": [
            {
                "day_number": 1,
                "items": [
                    { "time_slot": "morning", "place_id": "dl-ho-xuan-huong" },
                    { "time_slot": "lunch", "place_id": "dl-banh-mi-xiu-mai-bh" },
                    { "time_slot": "afternoon", "place_id": "dl-an-cafe" },
                    { "time_slot": "evening", "place_id": "dl-nem-nuong-ba-hung" },
                    { "time_slot": "night", "place_id": "dl-hostel-pho-nui" }
                ]
            }
        ]
    })
    .to_string();

    let llm = Arc::new(ScriptedLlmClient::new(vec![Ok(scripted_json)]));
    let app = backend::build_router_with_llm(pool.clone(), llm.clone());

    let (status, body) = post_generate(
        app,
        json!({
            "destination_id": "da-lat",
            "days": 1,
            "travelers": 1,
            "budget_mode": "saving",
            "preferences": ["good_food"]
        }),
    )
    .await;

    assert_eq!(status, StatusCode::OK);
    assert_eq!(llm.prompts().len(), 1);
    assert_eq!(body["destination_id"], "da-lat");
    assert_eq!(body["destination_name"], "Đà Lạt");

    let items = body["days"][0]["items"].as_array().expect("day 1 items");
    let expected_ids = [
        "dl-ho-xuan-huong",
        "dl-banh-mi-xiu-mai-bh",
        "dl-an-cafe",
        "dl-nem-nuong-ba-hung",
    ];
    // The LLM's night lodging on the last (only) day is dropped: a 1-day trip stays no night.
    let actual_ids: Vec<&str> = items
        .iter()
        .map(|item| item["place_id"].as_str().expect("place_id"))
        .collect();
    assert_eq!(actual_ids, expected_ids);

    // Every name, coordinate, est_cost, and Review summary must come strictly from PostgreSQL.
    for item in items {
        let place_id = item["place_id"].as_str().unwrap();
        let db_row: (String, i64, f64, f64) = sqlx::query_as(
            "SELECT name, est_cost, ST_Y(coords::geometry) AS lat, ST_X(coords::geometry) AS lng \
             FROM places WHERE place_id = $1",
        )
        .bind(place_id)
        .fetch_one(&pool)
        .await
        .expect("fetch place from DB");

        assert_eq!(item["name"], db_row.0);
        assert_eq!(item["est_cost"].as_i64(), Some(db_row.1));
        assert!((item["lat"].as_f64().unwrap() - db_row.2).abs() < 1e-6);
        assert!((item["lng"].as_f64().unwrap() - db_row.3).abs() < 1e-6);
        assert!(item["review_summary"].is_object());
    }

    // Recomputed literal Place costs for 1 Traveler: 0 + 30_000 + 45_000 + 55_000 = 130_000 + movement.
    let movement_sum: i64 = items
        .iter()
        .map(|item| item["movement_est_cost"].as_i64().unwrap())
        .sum();
    assert_eq!(body["days"][0]["cost_breakdown"]["food"], 130_000);
    assert_eq!(body["days"][0]["cost_breakdown"]["tickets"], 0);
    assert_eq!(body["days"][0]["cost_breakdown"]["lodging"], 0);
    assert_eq!(body["days"][0]["cost_breakdown"]["movement"], movement_sum);
    assert_eq!(body["total_est_cost"], 130_000 + movement_sum);
}

#[tokio::test]
async fn slice_2_hallucinated_place_id_and_invented_fields_retry_once_then_succeed_or_fallback() {
    let pool = setup_test_pool().await;

    // Case A: First response invents a fake place_id; retry returns valid DB place_ids.
    let hallucinated_id = json!({
        "days": [
            {
                "day_number": 1,
                "items": [
                    { "time_slot": "morning", "place_id": "dl-invented-place-999" }
                ]
            }
        ]
    })
    .to_string();

    let valid_retry = json!({
        "days": [
            {
                "day_number": 1,
                "items": [
                    { "time_slot": "morning", "place_id": "dl-quang-truong-lam-vien" },
                    { "time_slot": "lunch", "place_id": "dl-banh-uot-long-ga-trang" },
                    { "time_slot": "night", "place_id": "dl-hostel-pho-nui" }
                ]
            }
        ]
    })
    .to_string();

    let retry_llm = Arc::new(ScriptedLlmClient::new(vec![
        Ok(hallucinated_id),
        Ok(valid_retry),
    ]));
    let (status_a, body_a) = post_generate(
        backend::build_router_with_llm(pool.clone(), retry_llm.clone()),
        json!({
            "destination_id": "da-lat",
            "days": 1,
            "budget_mode": "saving",
            "preferences": []
        }),
    )
    .await;

    assert_eq!(status_a, StatusCode::OK);
    let prompts_a = retry_llm.prompts();
    assert_eq!(prompts_a.len(), 2, "must retry once after invalid place_id");
    assert!(prompts_a[0].retry_error.is_none());
    assert!(
        prompts_a[1]
            .retry_error
            .as_deref()
            .is_some_and(|msg| msg.contains("dl-invented-place-999")),
        "retry prompt must carry validation error details"
    );
    let ids_a: Vec<&str> = body_a["days"][0]["items"]
        .as_array()
        .unwrap()
        .iter()
        .map(|item| item["place_id"].as_str().unwrap())
        .collect();
    assert_eq!(
        ids_a,
        vec!["dl-quang-truong-lam-vien", "dl-banh-uot-long-ga-trang"]
    );

    // Case B: First response injects invented price/name fields (rejected by deny_unknown_fields),
    // and retry returns malformed JSON -> safely falls back to deterministic non-AI ordering.
    let invented_extra_field = json!({
        "days": [
            {
                "day_number": 1,
                "items": [
                    {
                        "time_slot": "morning",
                        "place_id": "dl-ho-xuan-huong",
                        "name": "Fake Invented Name",
                        "est_cost": 9999999
                    }
                ]
            }
        ]
    })
    .to_string();

    let fallback_llm = Arc::new(ScriptedLlmClient::new(vec![
        Ok(invented_extra_field),
        Ok("{not valid json".to_string()),
    ]));
    let (status_b, body_b) = post_generate(
        backend::build_router_with_llm(pool.clone(), fallback_llm.clone()),
        json!({
            "destination_id": "da-lat",
            "days": 1,
            "budget_mode": "saving",
            "preferences": ["good_food"]
        }),
    )
    .await;

    assert_eq!(status_b, StatusCode::OK);
    assert_eq!(
        fallback_llm.prompts().len(),
        2,
        "must stop after 1 retry and fall back"
    );
    let items_b = body_b["days"][0]["items"].as_array().unwrap();
    assert!(!items_b.is_empty());
    for item in items_b {
        assert_ne!(item["name"], "Fake Invented Name");
        let place_id = item["place_id"].as_str().unwrap();
        let exists: bool = sqlx::query_scalar(
            "SELECT EXISTS(SELECT 1 FROM places WHERE place_id = $1 AND destination_id = 'da-lat')",
        )
        .bind(place_id)
        .fetch_one(&pool)
        .await
        .unwrap();
        assert!(exists, "fallback item {place_id} must come from DB");
    }

    // Case C: Duplicate non-lodging place_id across 2 days is rejected and falls back cleanly.
    let dup_across_days = json!({
        "days": [
            {
                "day_number": 1,
                "items": [
                    { "time_slot": "morning", "place_id": "dl-ho-xuan-huong" }
                ]
            },
            {
                "day_number": 2,
                "items": [
                    { "time_slot": "morning", "place_id": "dl-ho-xuan-huong" }
                ]
            }
        ]
    })
    .to_string();

    let dup_llm = Arc::new(ScriptedLlmClient::new(vec![
        Ok(dup_across_days.clone()),
        Ok(dup_across_days),
    ]));
    let (status_c, body_c) = post_generate(
        backend::build_router_with_llm(pool, dup_llm.clone()),
        json!({
            "destination_id": "da-lat",
            "days": 2,
            "budget_mode": "saving",
            "preferences": []
        }),
    )
    .await;

    assert_eq!(status_c, StatusCode::OK);
    assert_eq!(dup_llm.prompts().len(), 2);
    let day1_first = body_c["days"][0]["items"][0]["place_id"].as_str().unwrap();
    let day2_first = body_c["days"][1]["items"][0]["place_id"].as_str().unwrap();
    assert_ne!(day1_first, day2_first);
}

#[derive(Clone)]
struct CapturedHttpCall {
    path: String,
    headers: Vec<(String, String)>,
    body: Value,
}

async fn spawn_mock_provider_server<F, Fut>(
    handler: F,
) -> (String, Arc<Mutex<Vec<CapturedHttpCall>>>)
where
    F: Fn(String, HeaderMap, Value) -> Fut + Clone + Send + Sync + 'static,
    Fut: std::future::Future<Output = (StatusCode, Value)> + Send + 'static,
{
    let captured = Arc::new(Mutex::new(Vec::new()));
    let captured_clone = captured.clone();

    let app = axum::Router::new().fallback(post(
        move |uri: axum::http::Uri, headers: HeaderMap, axum::Json(body): axum::Json<Value>| {
            let captured_inner = captured_clone.clone();
            let handler_inner = handler.clone();
            async move {
                let header_pairs = headers
                    .iter()
                    .map(|(k, v)| {
                        (
                            k.as_str().to_ascii_lowercase(),
                            v.to_str().unwrap_or("").to_string(),
                        )
                    })
                    .collect();
                captured_inner.lock().unwrap().push(CapturedHttpCall {
                    path: uri.path().to_string(),
                    headers: header_pairs,
                    body: body.clone(),
                });
                let (status, resp) = handler_inner(uri.path().to_string(), headers, body).await;
                (status, axum::Json(resp))
            }
        },
    ));

    let listener = TcpListener::bind("127.0.0.1:0")
        .await
        .expect("bind mock server");
    let addr = listener.local_addr().expect("local addr");
    tokio::spawn(async move {
        axum::serve(listener, app)
            .await
            .expect("serve mock provider");
    });

    (format!("http://{addr}"), captured)
}

#[tokio::test]
async fn slice_3_provider_http_500_and_timeout_trigger_safe_non_ai_fallback() {
    let pool = setup_test_pool().await;

    // 1) OpenAiStructuredClient hitting HTTP 500 must fall back cleanly to 200 OK deterministic Itinerary.
    let (err_base_url, err_calls) = spawn_mock_provider_server(|_, _, _| async {
        (
            StatusCode::INTERNAL_SERVER_ERROR,
            json!({ "error": { "message": "upstream outage" } }),
        )
    })
    .await;

    let openai_500 = Arc::new(OpenAiStructuredClient::new(
        "test-openai-key",
        err_base_url,
        "gpt-4.1-nano",
        Duration::from_secs(2),
    ));
    let (status_500, body_500) = post_generate(
        backend::build_router_with_llm(pool.clone(), openai_500),
        json!({
            "destination_id": "da-lat",
            "days": 1,
            "budget_mode": "saving",
            "preferences": ["good_food"]
        }),
    )
    .await;

    assert_eq!(status_500, StatusCode::OK);
    assert_eq!(err_calls.lock().unwrap().len(), 1);
    assert!(!body_500["days"][0]["items"].as_array().unwrap().is_empty());

    // 2) OpenAiStructuredClient hitting request timeout must fall back cleanly to 200 OK.
    let (slow_base_url, slow_calls) = spawn_mock_provider_server(|_, _, _| async {
        tokio::time::sleep(Duration::from_millis(400)).await;
        (StatusCode::OK, json!({}))
    })
    .await;

    let openai_timeout = Arc::new(OpenAiStructuredClient::new(
        "test-openai-key",
        slow_base_url,
        "gpt-4.1-nano",
        Duration::from_millis(100),
    ));
    let (status_timeout, body_timeout) = post_generate(
        backend::build_router_with_llm(pool.clone(), openai_timeout),
        json!({
            "destination_id": "da-lat",
            "days": 1,
            "budget_mode": "comfort",
            "preferences": ["rest"]
        }),
    )
    .await;

    assert_eq!(status_timeout, StatusCode::OK);
    assert_eq!(slow_calls.lock().unwrap().len(), 1);
    assert!(
        !body_timeout["days"][0]["items"]
            .as_array()
            .unwrap()
            .is_empty()
    );

    // 3) GeminiStructuredClient hitting HTTP 500 must also fall back cleanly to 200 OK.
    let (gemini_err_url, gemini_err_calls) = spawn_mock_provider_server(|_, _, _| async {
        (
            StatusCode::SERVICE_UNAVAILABLE,
            json!({ "error": { "message": "temporary unavailable" } }),
        )
    })
    .await;

    let gemini_503 = Arc::new(GeminiStructuredClient::new(
        "test-gemini-key",
        gemini_err_url,
        "gemini-2.5-flash-lite",
        Duration::from_secs(2),
    ));
    let (status_gemini, body_gemini) = post_generate(
        backend::build_router_with_llm(pool, gemini_503),
        json!({
            "destination_id": "da-lat",
            "days": 1,
            "budget_mode": "saving",
            "preferences": []
        }),
    )
    .await;

    assert_eq!(status_gemini, StatusCode::OK);
    assert_eq!(gemini_err_calls.lock().unwrap().len(), 1);
    assert!(
        !body_gemini["days"][0]["items"]
            .as_array()
            .unwrap()
            .is_empty()
    );
}

#[tokio::test]
async fn slice_4_no_pii_sent_to_llm_and_schema_contains_zero_user_strings() {
    let pool = setup_test_pool().await;

    let valid_selection = json!({
        "days": [
            {
                "day_number": 1,
                "items": [
                    { "time_slot": "morning", "place_id": "dl-ho-xuan-huong" },
                    { "time_slot": "lunch", "place_id": "dl-banh-mi-xiu-mai-bh" }
                ]
            }
        ]
    })
    .to_string();

    let llm = Arc::new(ScriptedLlmClient::new(vec![Ok(valid_selection)]));
    let app = backend::build_router_with_llm(pool, llm.clone());

    let response = app
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/api/itineraries/generate")
                .header("content-type", "application/json")
                .header("authorization", "Bearer super-secret-jwt-999")
                .header("x-traveler-email", "header-secret@example.com")
                .body(Body::from(
                    json!({
                        "destination_id": "da-lat",
                        "days": 1,
                        "budget_mode": "saving",
                        "traveler_email": "body-secret@example.com",
                        "traveler_phone": "+84987654321",
                        "preferences": [
                            "good_food",
                            "alice.nguyen@example.com",
                            "+84901234567",
                            "0912-345-678",
                            "user_id=usr-42",
                            "name=Alice Nguyen",
                            "Bearer leaked-token-xyz",
                            "nice_views alice.nguyen@example.com"
                        ]
                    })
                    .to_string(),
                ))
                .expect("build request"),
        )
        .await
        .expect("execute request");

    assert_eq!(response.status(), StatusCode::OK);

    let prompts = llm.prompts();
    assert_eq!(prompts.len(), 1);
    let prompt = &prompts[0];

    assert_eq!(prompt.preferences, vec!["good_food", "nice_views"]);

    let combined_prompt = format!("{}\n{}", prompt.system_instructions, prompt.user_prompt);
    for forbidden_pii in [
        "alice.nguyen@example.com",
        "header-secret@example.com",
        "body-secret@example.com",
        "+84901234567",
        "+84987654321",
        "0912-345-678",
        "usr-42",
        "Alice Nguyen",
        "leaked-token-xyz",
        "super-secret-jwt-999",
    ] {
        assert!(
            !combined_prompt.contains(forbidden_pii),
            "LLM prompt leaked PII token '{forbidden_pii}': {combined_prompt}"
        );
    }

    // Strict JSON Schema must have zero user-supplied strings and disallow extra properties.
    let schema = itinerary_selection_json_schema();
    let schema_text = schema.to_string();
    assert!(!schema_text.contains("da-lat"));
    assert!(!schema_text.contains("good_food"));
    assert_eq!(schema["additionalProperties"], json!(false));
    assert_eq!(
        schema["properties"]["days"]["items"]["additionalProperties"],
        json!(false)
    );
    assert_eq!(
        schema["properties"]["days"]["items"]["properties"]["items"]["items"]["additionalProperties"],
        json!(false)
    );

    // Price ranges in VND remain intact while phone/email PII is stripped.
    assert_eq!(
        backend::llm::strip_pii(
            "Khoảng 100.000 - 150.000 VND, liên hệ 0901234567 hoặc alice@example.com"
        ),
        "Khoảng 100.000 - 150.000 VND, liên hệ hoặc"
    );
}

#[tokio::test]
async fn slice_5_openai_and_gemini_adapters_send_strict_schema_and_differentiate_saving_vs_comfort()
{
    let pool = setup_test_pool().await;

    // 1) OpenAiStructuredClient with BudgetMode=saving against local mock HTTP server.
    let (openai_url, openai_calls) = spawn_mock_provider_server(|_, _, _| async {
        let selection = json!({
            "days": [
                {
                    "day_number": 1,
                    "items": [
                        { "time_slot": "morning", "place_id": "dl-ho-xuan-huong" },
                        { "time_slot": "lunch", "place_id": "dl-banh-mi-xiu-mai-bh" },
                        { "time_slot": "afternoon", "place_id": "dl-an-cafe" },
                        { "time_slot": "night", "place_id": "dl-hostel-pho-nui" }
                    ]
                }
            ]
        })
        .to_string();
        (
            StatusCode::OK,
            json!({
                "choices": [
                    { "message": { "content": selection } }
                ]
            }),
        )
    })
    .await;

    let openai_client = Arc::new(OpenAiStructuredClient::new(
        "sk-test-123",
        openai_url,
        "gpt-4.1-nano",
        Duration::from_secs(2),
    ));
    let (saving_status, saving_body) = post_generate(
        backend::build_router_with_llm(pool.clone(), openai_client),
        json!({
            "destination_id": "da-lat",
            "days": 1,
            "budget_mode": "saving",
            "preferences": ["good_food", "secret@example.com"]
        }),
    )
    .await;
    assert_eq!(saving_status, StatusCode::OK);

    let recorded_openai = openai_calls.lock().unwrap().clone();
    assert_eq!(recorded_openai.len(), 1);
    assert_eq!(recorded_openai[0].path, "/chat/completions");
    assert!(
        recorded_openai[0]
            .headers
            .iter()
            .any(|(k, v)| k == "authorization" && v == "Bearer sk-test-123")
    );
    assert_eq!(recorded_openai[0].body["model"], "gpt-4.1-nano");
    assert_eq!(
        recorded_openai[0].body["response_format"]["type"],
        "json_schema"
    );
    assert_eq!(
        recorded_openai[0].body["response_format"]["json_schema"]["strict"],
        true
    );
    assert_eq!(
        recorded_openai[0].body["response_format"]["json_schema"]["name"],
        "itinerary_selection"
    );
    let openai_system = recorded_openai[0].body["messages"][0]["content"]
        .as_str()
        .unwrap();
    let openai_user = recorded_openai[0].body["messages"][1]["content"]
        .as_str()
        .unwrap();
    assert!(openai_system.contains("SAVING"));
    assert!(openai_system.contains("BudgetTier"));
    assert!(!openai_user.contains("secret@example.com"));

    // 2) GeminiStructuredClient with BudgetMode=comfort against local mock HTTP server.
    let (gemini_url, gemini_calls) = spawn_mock_provider_server(|_, _, _| async {
        let selection = json!({
            "days": [
                {
                    "day_number": 1,
                    "items": [
                        { "time_slot": "morning", "place_id": "dl-thung-lung-tinh-yeu" },
                        { "time_slot": "lunch", "place_id": "dl-com-nieu-nhu-ngoc" },
                        { "time_slot": "afternoon", "place_id": "dl-horizon-coffee" },
                        { "time_slot": "night", "place_id": "dl-resort-ho-tuyen-lam" }
                    ]
                }
            ]
        })
        .to_string();
        (
            StatusCode::OK,
            json!({
                "candidates": [
                    {
                        "content": {
                            "parts": [{ "text": selection }]
                        }
                    }
                ]
            }),
        )
    })
    .await;

    let gemini_client = Arc::new(GeminiStructuredClient::new(
        "gem-test-456",
        gemini_url,
        "gemini-2.5-flash-lite",
        Duration::from_secs(2),
    ));
    let (comfort_status, comfort_body) = post_generate(
        backend::build_router_with_llm(pool, gemini_client),
        json!({
            "destination_id": "da-lat",
            "days": 1,
            "budget_mode": "comfort",
            "preferences": ["rest", "nice_views"]
        }),
    )
    .await;
    assert_eq!(comfort_status, StatusCode::OK);

    let recorded_gemini = gemini_calls.lock().unwrap().clone();
    assert_eq!(recorded_gemini.len(), 1);
    assert_eq!(
        recorded_gemini[0].path,
        "/models/gemini-2.5-flash-lite:generateContent"
    );
    assert!(
        recorded_gemini[0]
            .headers
            .iter()
            .any(|(k, v)| k == "x-goog-api-key" && v == "gem-test-456")
    );
    assert_eq!(
        recorded_gemini[0].body["generation_config"]["response_mime_type"],
        "application/json"
    );
    assert!(recorded_gemini[0].body["generation_config"]["response_json_schema"].is_object());
    let gemini_system = recorded_gemini[0].body["system_instruction"]["parts"][0]["text"]
        .as_str()
        .unwrap();
    assert!(gemini_system.contains("COMFORT"));
    assert_ne!(openai_system, gemini_system);

    // Resulting saving vs comfort itineraries must differ materially.
    assert_ne!(saving_body["days"], comfort_body["days"]);
    assert!(
        comfort_body["total_est_cost"].as_i64().unwrap()
            > saving_body["total_est_cost"].as_i64().unwrap() * 2
    );
}
