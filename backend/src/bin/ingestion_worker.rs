use std::path::PathBuf;
use std::time::Duration;

use backend::ingestion::{
    CuratedPermittedFeedConnector, DEFAULT_TIKTOK_OEMBED_URL, IngestionError, IngestionReport,
    OsmOverpassConnector, PermittedSourceConnector, YouTubeDataApiConnector,
    ingest_curated_tiktok_feed, ingest_from_connector, load_destination,
};
use sqlx::PgPool;

const DEFAULT_INTERVAL_SECS: u64 = 3600;
const DEFAULT_USER_AGENT: &str = "TravelAppIngestionWorker/0.1 (+https://travelapp.example)";

struct WorkerConfig {
    once: bool,
    smoke_check: bool,
    interval_secs: u64,
    feed_path: Option<PathBuf>,
    tiktok_feed_path: Option<PathBuf>,
    youtube_query: Option<String>,
    overpass_ql: Option<String>,
    destination: String,
}

impl WorkerConfig {
    fn from_args_and_env() -> Result<Self, String> {
        let mut once = false;
        let mut smoke_check = false;
        let mut interval_secs = std::env::var("INGESTION_INTERVAL_SECS")
            .ok()
            .and_then(|v| v.parse::<u64>().ok())
            .unwrap_or(DEFAULT_INTERVAL_SECS);
        let mut feed_path = std::env::var("INGESTION_FEED_PATH")
            .ok()
            .filter(|s| !s.trim().is_empty())
            .map(PathBuf::from);
        let mut tiktok_feed_path: Option<PathBuf> = None;
        let mut youtube_query: Option<String> = None;
        let mut overpass_ql: Option<String> = None;
        let mut destination = "Đà Lạt".to_string();

        let mut args = std::env::args().skip(1);
        while let Some(arg) = args.next() {
            match arg.as_str() {
                "--once" => once = true,
                "--smoke-check" => smoke_check = true,
                "--interval-secs" => {
                    let raw = args
                        .next()
                        .ok_or_else(|| "--interval-secs requires a value".to_string())?;
                    interval_secs = raw
                        .parse::<u64>()
                        .map_err(|_| format!("invalid --interval-secs value '{raw}'"))?;
                    if interval_secs == 0 {
                        return Err("--interval-secs must be greater than 0".to_string());
                    }
                }
                "--feed" => {
                    let raw = args
                        .next()
                        .ok_or_else(|| "--feed requires a file path".to_string())?;
                    feed_path = Some(PathBuf::from(raw));
                }
                "--tiktok-feed" => {
                    let raw = args
                        .next()
                        .ok_or_else(|| "--tiktok-feed requires a file path".to_string())?;
                    tiktok_feed_path = Some(PathBuf::from(raw));
                }
                "--youtube-query" => {
                    let raw = args
                        .next()
                        .ok_or_else(|| "--youtube-query requires a query".to_string())?;
                    youtube_query = Some(raw);
                }
                "--overpass-ql" => {
                    let raw = args
                        .next()
                        .ok_or_else(|| "--overpass-ql requires a query".to_string())?;
                    overpass_ql = Some(raw);
                }
                "--destination" => {
                    let raw = args
                        .next()
                        .ok_or_else(|| "--destination requires a value".to_string())?;
                    destination = raw;
                }
                unknown => return Err(format!("unknown argument '{unknown}'")),
            }
        }

        Ok(Self {
            once,
            smoke_check,
            interval_secs,
            feed_path,
            tiktok_feed_path,
            youtube_query,
            overpass_ql,
            destination,
        })
    }
}

async fn build_connectors(
    pool: &PgPool,
    config: &WorkerConfig,
) -> Result<Vec<Box<dyn PermittedSourceConnector>>, IngestionError> {
    let mut connectors: Vec<Box<dyn PermittedSourceConnector>> = Vec::new();

    if let Some(path) = &config.feed_path {
        connectors.push(Box::new(CuratedPermittedFeedConnector::from_file(path)?));
    }

    if let Some(query) = &config.youtube_query {
        let api_key = std::env::var("YOUTUBE_API_KEY").map_err(|_| {
            IngestionError::InvalidInput(
                "YOUTUBE_API_KEY env var is required for --youtube-query".to_string(),
            )
        })?;
        let dest = load_destination(pool, &config.destination).await?;
        let base_url = std::env::var("YOUTUBE_API_BASE_URL")
            .unwrap_or_else(|_| backend::ingestion::DEFAULT_YOUTUBE_API_BASE_URL.to_string());
        connectors.push(Box::new(YouTubeDataApiConnector::new(
            base_url,
            api_key,
            query.clone(),
            dest.destination_id,
            Some(dest.province),
            dest.center_lat,
            dest.center_lng,
        )));
    }

    if let Some(ql) = &config.overpass_ql {
        let base_url = std::env::var("OVERPASS_API_URL")
            .unwrap_or_else(|_| backend::ingestion::DEFAULT_OVERPASS_API_URL.to_string());
        let user_agent =
            std::env::var("OVERPASS_USER_AGENT").unwrap_or_else(|_| DEFAULT_USER_AGENT.to_string());
        connectors.push(Box::new(OsmOverpassConnector::new(
            base_url,
            user_agent,
            config.destination.clone(),
            None,
            ql.clone(),
        )));
    }

    if connectors.is_empty() && config.tiktok_feed_path.is_none() {
        return Err(IngestionError::InvalidInput(
            "no permitted source configured; pass --feed <path>, --tiktok-feed <path>, --youtube-query <q>, or --overpass-ql <ql>"
                .to_string(),
        ));
    }

    Ok(connectors)
}

async fn run_ingestion_pass(
    pool: &PgPool,
    connectors: &[Box<dyn PermittedSourceConnector>],
    tiktok_feed_path: Option<&PathBuf>,
) -> Result<IngestionReport, IngestionError> {
    let mut total = IngestionReport::default();
    for connector in connectors {
        let report = ingest_from_connector(pool, connector.as_ref()).await?;
        println!(
            "connector={} fetched={} places_inserted={} places_dedup={} reviews_upserted={} chunks_inserted={} chunks_dedup={}",
            connector.connector_name(),
            report.fetched_records,
            report.places_inserted,
            report.places_deduplicated,
            report.reviews_upserted,
            report.chunks_inserted,
            report.chunks_deduplicated,
        );
        total.fetched_records += report.fetched_records;
        total.destinations_upserted += report.destinations_upserted;
        total.places_inserted += report.places_inserted;
        total.places_deduplicated += report.places_deduplicated;
        total.reviews_upserted += report.reviews_upserted;
        total.chunks_inserted += report.chunks_inserted;
        total.chunks_deduplicated += report.chunks_deduplicated;
    }

    if let Some(path) = tiktok_feed_path {
        let feed = std::fs::read_to_string(path).map_err(|err| {
            IngestionError::InvalidInput(format!("failed to read {}: {err}", path.display()))
        })?;
        let oembed_url = std::env::var("TIKTOK_OEMBED_URL")
            .unwrap_or_else(|_| DEFAULT_TIKTOK_OEMBED_URL.to_string());
        let report = ingest_curated_tiktok_feed(pool, &feed, &oembed_url).await?;
        for (url, reason) in &report.skipped {
            println!("skipped url={url} reason={reason}");
        }
        println!(
            "connector=tiktok-oembed reviews_upserted={} reviews_unchanged={} skipped={}",
            report.reviews_upserted,
            report.reviews_unchanged,
            report.skipped.len(),
        );
        total.reviews_upserted += report.reviews_upserted;
    }
    Ok(total)
}

#[tokio::main]
async fn main() {
    let config = WorkerConfig::from_args_and_env().unwrap_or_else(|err| {
        eprintln!("worker config error: {err}");
        std::process::exit(2);
    });

    let pool = backend::connect_and_migrate(5)
        .await
        .expect("failed to connect to PostgreSQL + PostGIS and run migrations");

    if config.smoke_check {
        println!("TravelApp offline ingestion worker ready");
        return;
    }

    let connectors = build_connectors(&pool, &config)
        .await
        .unwrap_or_else(|err| {
            eprintln!("permitted source configuration error: {err}");
            std::process::exit(2);
        });

    if config.once {
        if let Err(err) =
            run_ingestion_pass(&pool, &connectors, config.tiktok_feed_path.as_ref()).await
        {
            eprintln!("ingestion pass failed: {err}");
            std::process::exit(1);
        }
        return;
    }

    let interval = Duration::from_secs(config.interval_secs);
    loop {
        if let Err(err) =
            run_ingestion_pass(&pool, &connectors, config.tiktok_feed_path.as_ref()).await
        {
            eprintln!("ingestion pass error (will retry next interval): {err}");
        }

        tokio::select! {
            _ = tokio::time::sleep(interval) => {}
            _ = tokio::signal::ctrl_c() => {
                println!("ingestion worker shutting down");
                break;
            }
        }
    }
}
