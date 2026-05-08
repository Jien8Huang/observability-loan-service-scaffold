using System.Diagnostics;

namespace YouLend.LoanApi.Logging;

/// <summary>
/// ASP.NET middleware that pushes a logging scope containing the active OTel
/// trace_id/span_id, formatted with Datadog's <c>dd.trace_id</c> / <c>dd.span_id</c>
/// convention, plus service/env/version tags.
///
/// Combined with <c>JsonConsoleFormatter</c> (IncludeScopes = true), this means
/// every log line emitted within the request scope is auto-enriched with the
/// keys Datadog uses to join logs to APM traces.
///
/// Format: 128-bit hex (32 chars) for trace_id, 64-bit hex (16 chars) for span_id.
/// Datadog APM 7.41+ accepts the 128-bit hex form natively for log↔trace correlation
/// when the log indexing is configured for it (see RUNBOOK.md "Trace ↔ Log Correlation").
/// </summary>
public sealed class DatadogTraceEnricherMiddleware
{
    private readonly RequestDelegate _next;
    private readonly ILogger<DatadogTraceEnricherMiddleware> _logger;
    private readonly string _service;
    private readonly string _env;
    private readonly string _version;

    public DatadogTraceEnricherMiddleware(
        RequestDelegate next,
        ILogger<DatadogTraceEnricherMiddleware> logger,
        IConfiguration config)
    {
        _next = next;
        _logger = logger;
        _service = config["DD_SERVICE"] ?? "loan-api";
        _env = config["DD_ENV"] ?? "local";
        _version = config["DD_VERSION"] ?? "0.0.0-dev";
    }

    public async Task InvokeAsync(HttpContext context)
    {
        var activity = Activity.Current;
        var traceId = activity?.TraceId.ToHexString() ?? string.Empty;
        var spanId = activity?.SpanId.ToHexString() ?? string.Empty;

        using var scope = _logger.BeginScope(new Dictionary<string, object>
        {
            ["dd.trace_id"] = traceId,
            ["dd.span_id"] = spanId,
            ["dd.service"] = _service,
            ["dd.env"] = _env,
            ["dd.version"] = _version,
        });

        await _next(context);
    }
}

public static class DatadogTraceEnricherExtensions
{
    public static IApplicationBuilder UseDatadogTraceEnricher(this IApplicationBuilder app)
        => app.UseMiddleware<DatadogTraceEnricherMiddleware>();
}
