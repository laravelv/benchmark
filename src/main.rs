use laravel::Application;

fn main() -> std::process::ExitCode {
    Application::configure()
        .with_routing(|routing, _| {
            routing.routes(|route| {
                route.get("/", || async { "Home" });
                route.get("/tasks", || async { "[]" });
                route.post("/tasks", || async { "hello" });
            });
        })
        .run()
}