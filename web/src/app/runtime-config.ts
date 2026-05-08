/**
 * Runtime configuration injected via `assets/config.js` at container start.
 * See web/entrypoint.sh for the production-time templating from env vars.
 */
export interface RuntimeConfig {
  auth0Domain: string;
  auth0ClientId: string;
  auth0Audience: string;
  apiBaseUrl: string;
}

declare global {
  interface Window {
    __APP_CONFIG__?: RuntimeConfig;
  }
}

export function getRuntimeConfig(): RuntimeConfig {
  const cfg = window.__APP_CONFIG__;
  if (!cfg) {
    throw new Error('Runtime config missing. Did assets/config.js fail to load?');
  }
  return cfg;
}
