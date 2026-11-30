const DEFAULT_BIND_ADDR: &str = "0.0.0.0:3000";

#[tokio::main]
async fn main() {
    let bind_addr = std::env::var("BIND_ADDR").unwrap_or_else(|_| DEFAULT_BIND_ADDR.to_string());

    let pool = backend::connect_and_migrate(10)
        .await
        .expect("failed to connect to PostgreSQL + PostGIS and run migrations");

    if std::env::args().any(|arg| arg == "--smoke-check") {
        println!("TravelApp Rust service ready");
        return;
    }

    let listener = tokio::net::TcpListener::bind(&bind_addr)
        .await
        .expect("failed to bind TCP listener");
    println!("TravelApp Rust service listening on {bind_addr}");

    axum::serve(listener, backend::build_router(pool))
        .await
        .expect("HTTP server failed");
}
