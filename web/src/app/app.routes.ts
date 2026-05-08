import { Routes } from '@angular/router';
import { AuthGuard } from '@auth0/auth0-angular';

export const routes: Routes = [
  {
    path: '',
    redirectTo: 'loans',
    pathMatch: 'full',
  },
  {
    path: 'loans',
    loadComponent: () =>
      import('./features/loans/loan-list.component').then((m) => m.LoanListComponent),
    canActivate: [AuthGuard],
  },
  {
    path: 'callback',
    loadComponent: () =>
      import('./features/auth/callback.component').then((m) => m.CallbackComponent),
  },
  {
    path: '**',
    redirectTo: 'loans',
  },
];
