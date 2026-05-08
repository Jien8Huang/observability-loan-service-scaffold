// Runtime config defaults used by `ng serve` for local development.
// In production this file is overwritten by web/entrypoint.sh from env vars
// (AUTH0_DOMAIN, AUTH0_CLIENT_ID, AUTH0_AUDIENCE, API_BASE_URL) at container start,
// so the same Docker image runs unmodified across environments.
window.__APP_CONFIG__ = {
  auth0Domain: 'YOUR_AUTH0_DOMAIN.eu.auth0.com',
  auth0ClientId: 'YOUR_AUTH0_CLIENT_ID',
  auth0Audience: '',
  apiBaseUrl: 'http://localhost:5000',
};
