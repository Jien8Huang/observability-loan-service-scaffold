# syntax=docker/dockerfile:1.7
# Multi-stage build for the .NET 8 Loan API.
# Stage 1 publishes the app; stage 2 ships only the runtime + published output.

ARG DOTNET_SDK_TAG=8.0
ARG DOTNET_RUNTIME_TAG=8.0

FROM mcr.microsoft.com/dotnet/sdk:${DOTNET_SDK_TAG} AS build
WORKDIR /src

# Restore on csproj only — keeps layer cache hot when source changes.
COPY src/LoanApi.csproj src/
RUN dotnet restore src/LoanApi.csproj

COPY src/ src/
RUN dotnet publish src/LoanApi.csproj \
    -c Release \
    -o /app \
    --no-restore \
    /p:UseAppHost=false

FROM mcr.microsoft.com/dotnet/aspnet:${DOTNET_RUNTIME_TAG} AS runtime
WORKDIR /app

# Pull in upstream security fixes for Debian packages present in the base image.
# This reduces Trivy findings where a fixed version already exists.
USER root
RUN apt-get update \
    && apt-get upgrade -y \
    && rm -rf /var/lib/apt/lists/*

# Run as non-root for least privilege. UID 1000 matches the base image's `app` user
# in 8.0 ASP.NET runtime images.
USER app

ENV ASPNETCORE_URLS=http://0.0.0.0:8080 \
    ASPNETCORE_ENVIRONMENT=Production \
    DOTNET_PRINT_TELEMETRY_MESSAGE=false \
    DOTNET_GENERATE_ASPNET_CERTIFICATE=false

EXPOSE 8080

COPY --from=build /app ./

# Datadog/OTel and DD_* env vars are set by the Helm chart (see infra/helm/youlend-loan).
# Healthcheck shape mirrors the Kubernetes liveness/readiness probes for parity.
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
    CMD wget -qO- http://localhost:8080/health || exit 1

ENTRYPOINT ["dotnet", "YouLend.LoanApi.dll"]
