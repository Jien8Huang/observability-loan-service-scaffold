import { ChangeDetectionStrategy, Component, inject } from '@angular/core';
import { RouterOutlet } from '@angular/router';
import { CommonModule } from '@angular/common';
import { AuthService } from '@auth0/auth0-angular';

@Component({
  selector: 'yl-root',
  standalone: true,
  imports: [CommonModule, RouterOutlet],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <header class="topbar">
      <div class="brand">
        <span class="logo">¥L</span>
        <h1>YouLend &middot; Loan Service</h1>
      </div>
      <nav>
        <ng-container *ngIf="auth.isAuthenticated$ | async; else loginButton">
          <span class="user">{{ (auth.user$ | async)?.email }}</span>
          <button class="secondary" (click)="logout()">Sign out</button>
        </ng-container>
        <ng-template #loginButton>
          <button (click)="login()">Sign in</button>
        </ng-template>
      </nav>
    </header>

    <main>
      <router-outlet></router-outlet>
    </main>

    <footer>
      <span>Take-home demo &middot; tear-down date in README</span>
    </footer>
  `,
  styles: [
    `
      .topbar {
        display: flex;
        justify-content: space-between;
        align-items: center;
        padding: 1rem 2rem;
        background: var(--surface);
        border-bottom: 1px solid var(--border);
      }
      .brand {
        display: flex;
        align-items: center;
        gap: 0.75rem;
      }
      .brand h1 {
        font-size: 1rem;
        margin: 0;
        font-weight: 600;
      }
      .logo {
        display: inline-flex;
        align-items: center;
        justify-content: center;
        width: 2rem;
        height: 2rem;
        border-radius: 8px;
        background: var(--accent);
        color: #0f172a;
        font-weight: 800;
      }
      nav {
        display: flex;
        align-items: center;
        gap: 0.75rem;
      }
      .user {
        color: var(--fg-muted);
        font-size: 0.875rem;
      }
      main {
        max-width: 960px;
        margin: 0 auto;
        padding: 2rem;
      }
      footer {
        padding: 1rem 2rem;
        color: var(--fg-muted);
        font-size: 0.8rem;
        text-align: center;
      }
    `,
  ],
})
export class AppComponent {
  protected readonly auth = inject(AuthService);

  login(): void {
    this.auth.loginWithRedirect();
  }

  logout(): void {
    this.auth.logout({ logoutParams: { returnTo: window.location.origin } });
  }
}
