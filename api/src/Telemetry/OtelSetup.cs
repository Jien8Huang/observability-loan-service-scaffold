using OpenTelemetry;
using OpenTelemetry.Metrics;
using OpenTelemetry.Resources;
using OpenTelemetry.Trace;

namespace YouLend.LoanApi.Telemetry;

/// <summary>
/// OpenTelemetry SDK configuration. Vendor-neutral instrumentation; the OTLP exporter
/// targets whatever host:port is set in <c>OTEL_EXPORTER_OTLP_ENDPOINT</c>. In production
/// this points at the Datadog Agent's OTLP HTTP receiver on the node's host IP.
/// </summary>
public static class OtelSetup
{
    public static IServiceCollection AddOtel(this IServiceCollection services, IConfiguration config)
    {
        var serviceName = config["DD_SERVICE"] ?? "loan-api";
        var serviceVersion = config["DD_VERSION"] ?? "0.0.0-dev";
        var serviceEnv = config["DD_ENV"] ?? "local";

        var resourceBuilder = ResourceBuilder.CreateDefault()
            .AddService(serviceName, serviceVersion: serviceVersion)
            .AddAttributes(new KeyValuePair<string, object>[]
            {
                new("deployment.environment", serviceEnv),
                new("service.namespace", "youlend"),
            });

        services.AddOpenTelemetry()
            .ConfigureResource(rb => rb
                .AddService(serviceName, serviceVersion: serviceVersion)
                .AddAttributes(new KeyValuePair<string, object>[]
                {
                    new("deployment.environment", serviceEnv),
                    new("service.namespace", "youlend"),
                }))
            .WithTracing(tracing => tracing
                .SetResourceBuilder(resourceBuilder)
                .AddAspNetCoreInstrumentation(opts =>
                {
                    opts.RecordException = true;
                    opts.Filter = ctx => !ctx.Request.Path.StartsWithSegments("/health");
                })
                .AddHttpClientInstrumentation()
                .AddOtlpExporter())
            .WithMetrics(metrics => metrics
                .SetResourceBuilder(resourceBuilder)
                .AddAspNetCoreInstrumentation()
                .AddHttpClientInstrumentation()
                .AddRuntimeInstrumentation()
                .AddOtlpExporter());

        return services;
    }
}
