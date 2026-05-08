import { Component, inject } from '@angular/core';
import { CommonModule } from '@angular/common';
import { Router } from '@angular/router';
import { AuthService } from '@auth0/auth0-angular';

@Component({
  selector: 'yl-callback',
  standalone: true,
  imports: [CommonModule],
  template: `
    <div class="callback">
      <p>Completing sign-in&hellip;</p>
    </div>
  `,
  styles: [`.callback { text-align: center; padding: 4rem 2rem; color: var(--fg-muted); }`],
})
export class CallbackComponent {
  constructor() {
    const auth = inject(AuthService);
    const router = inject(Router);
    auth.isAuthenticated$.subscribe((authed) => {
      if (authed) router.navigate(['/loans']);
    });
  }
}
