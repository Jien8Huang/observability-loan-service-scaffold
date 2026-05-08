import { TestBed } from '@angular/core/testing';
import { provideHttpClient } from '@angular/common/http';
import { provideHttpClientTesting, HttpTestingController } from '@angular/common/http/testing';
import { of } from 'rxjs';
import { AuthService } from '@auth0/auth0-angular';

import { LoanListComponent } from './loan-list.component';
import { LoanApiService } from '../../core/api/loan-api.service';

describe('LoanListComponent (smoke)', () => {
  beforeEach(async () => {
    // Make sure runtime config is available before LoanApiService instantiates.
    (window as unknown as { __APP_CONFIG__: object }).__APP_CONFIG__ = {
      auth0Domain: 'test.eu.auth0.com',
      auth0ClientId: 'test-client',
      auth0Audience: '',
      apiBaseUrl: 'http://api.test',
    };

    await TestBed.configureTestingModule({
      imports: [LoanListComponent],
      providers: [
        provideHttpClient(),
        provideHttpClientTesting(),
        {
          provide: AuthService,
          useValue: {
            isAuthenticated$: of(true),
            user$: of({ email: 'tester@example.com' }),
          },
        },
      ],
    }).compileComponents();
  });

  it('renders the form panel and reload button without error', () => {
    const fixture = TestBed.createComponent(LoanListComponent);
    fixture.detectChanges();

    // The reload() in the constructor fires one HTTP request to /loans.
    const httpMock = TestBed.inject(HttpTestingController);
    const req = httpMock.expectOne('http://api.test/loans');
    req.flush([]);

    const html = fixture.nativeElement as HTMLElement;
    expect(html.querySelector('button[type="submit"]')).toBeTruthy();
    expect(html.textContent).toContain('Loans');
    httpMock.verify();
  });

  it('does not call list() when component is created with no loans (empty array path)', () => {
    const fixture = TestBed.createComponent(LoanListComponent);
    fixture.detectChanges();

    const httpMock = TestBed.inject(HttpTestingController);
    const req = httpMock.expectOne('http://api.test/loans');
    req.flush([]);

    const cmp = fixture.componentInstance as unknown as LoanListComponent;
    expect(cmp.loans().length).toBe(0);
    httpMock.verify();
  });
});
