import { ApplicationConfig, provideZoneChangeDetection } from '@angular/core';
import { provideRouter, withComponentInputBinding } from '@angular/router';
import { provideHttpClient, withInterceptors } from '@angular/common/http';
import {
  provideAuth0,
  authHttpInterceptorFn,
} from '@auth0/auth0-angular';

import { routes } from './app.routes';
import { getRuntimeConfig } from './runtime-config';

const cfg = getRuntimeConfig();

export const appConfig: ApplicationConfig = {
  providers: [
    provideZoneChangeDetection({ eventCoalescing: true }),
    provideRouter(routes, withComponentInputBinding()),
    provideHttpClient(withInterceptors([authHttpInterceptorFn])),
    provideAuth0({
      domain: cfg.auth0Domain,
      clientId: cfg.auth0ClientId,
      authorizationParams: {
        redirect_uri: window.location.origin + '/callback',
        ...(cfg.auth0Audience ? { audience: cfg.auth0Audience } : {}),
      },
      httpInterceptor: {
        allowedList: [`${cfg.apiBaseUrl}/*`],
      },
      cacheLocation: 'localstorage',
    }),
  ],
};
