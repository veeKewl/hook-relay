# Restrict Cross-Origin Resource Sharing (CORS) to the known frontend origin(s).
# Configure ALLOWED_ORIGINS as a comma-separated list, e.g. "http://localhost:5173,https://app.hookrelay.dev"

Rails.application.config.middleware.insert_before 0, Rack::Cors do
  allow do
    origins ENV.fetch("ALLOWED_ORIGINS", "http://localhost:5173").split(",").map(&:strip)

    resource "/api/*",
      headers: :any,
      methods: %i[get post put patch delete options head],
      credentials: false
  end
end
