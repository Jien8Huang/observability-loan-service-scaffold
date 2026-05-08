using Microsoft.Extensions.Logging.Console;
using YouLend.LoanApi.Endpoints;
using YouLend.LoanApi.Logging;
using YouLend.LoanApi.Stores;
using YouLend.LoanApi.Telemetry;

var builder = WebApplication.CreateBuilder(args);

// Structured JSON stdout logging.
// `IncludeScopes = true` is the hook the DatadogTraceEnricher uses to inject
// dd.trace_id / dd.span_id / dd.service / dd.env / dd.version into every log line.
builder.Logging.ClearProviders();
builder.Logging.AddJsonConsole(opts =>
{
    opts.IncludeScopes = true;
    opts.TimestampFormat = "yyyy-MM-ddTHH:mm:ss.fffZ";
    opts.UseUtcTimestamp = true;
    opts.JsonWriterOptions = new System.Text.Json.JsonWriterOptions
    {
        Indented = false,
    };
});

builder.Services.AddSingleton<ILoanStore, InMemoryLoanStore>();
builder.Services.AddOtel(builder.Configuration);

builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();
builder.Services.AddProblemDetails();

builder.Services.AddCors(opts =>
{
    opts.AddDefaultPolicy(policy => policy
        .WithOrigins(
            "http://localhost:4200",
            builder.Configuration["AllowedOrigin"] ?? "https://example.invalid")
        .AllowAnyHeader()
        .AllowAnyMethod());
});

var app = builder.Build();

// All client traffic is routed through the SPA's nginx in both docker-compose and EKS
// (see web/nginx.conf — `location /api/` strips the prefix before proxying). The API
// therefore always sees clean paths like `/loans` and `/health` regardless of how the
// public URL is structured, which keeps the ASP.NET routing simple.

// Order matters: enricher must run after AspNetCoreInstrumentation creates the activity
// (which is wired into ASP.NET's request pipeline by OTel) so Activity.Current is populated.
app.UseDatadogTraceEnricher();
app.UseCors();

if (app.Environment.IsDevelopment())
{
    app.UseSwagger();
    app.UseSwaggerUI();
}

app.MapGet("/health", (ILoanStore store) => Results.Ok(new
{
    status = "ok",
    service = "loan-api",
    storedLoans = store.Count,
    uptimeSeconds = (long)(DateTime.UtcNow - Program.StartedAt).TotalSeconds,
}));

app.MapLoanEndpoints();

app.Run();

/// <summary>
/// Top-level statements in .NET 8 generate this Program class implicitly.
/// We expose it as <c>public partial</c> so tests can reference it via
/// <c>WebApplicationFactory&lt;Program&gt;</c> without InternalsVisibleTo gymnastics.
/// </summary>
public partial class Program
{
    internal static readonly DateTime StartedAt = DateTime.UtcNow;
}
