import { ChangeDetectionStrategy, Component, inject, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { catchError, finalize, of } from 'rxjs';

import { LoanApiService } from '../../core/api/loan-api.service';
import { CreateLoanRequest, Loan } from '../../core/api/loan.model';

@Component({
  selector: 'yl-loan-list',
  standalone: true,
  imports: [CommonModule, FormsModule],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <section class="layout">
      <aside class="form-panel">
        <h2>New loan</h2>
        <form (ngSubmit)="onCreate()" #loanForm="ngForm">
          <div class="field">
            <label for="borrowerName">Borrower name</label>
            <input id="borrowerName" name="borrowerName" required minlength="1"
                   [(ngModel)]="form.borrowerName" />
          </div>
          <div class="field">
            <label for="fundingAmount">Funding amount (£)</label>
            <input id="fundingAmount" name="fundingAmount" type="number" step="0.01" min="0.01" required
                   [(ngModel)]="form.fundingAmount" />
          </div>
          <div class="field">
            <label for="repaymentAmount">Repayment amount (£)</label>
            <input id="repaymentAmount" name="repaymentAmount" type="number" step="0.01" min="0.01" required
                   [(ngModel)]="form.repaymentAmount" />
          </div>
          <button type="submit" [disabled]="loanForm.invalid || creating()">
            {{ creating() ? 'Creating&hellip;' : 'Create loan' }}
          </button>
          <p class="error" *ngIf="error() as e">{{ e }}</p>
        </form>
      </aside>

      <div class="list-panel">
        <div class="filter-bar">
          <h2>Loans <span class="count">({{ loans().length }})</span></h2>
          <div class="filter-controls">
            <input placeholder="Filter by borrower name&hellip;"
                   [(ngModel)]="borrowerFilter"
                   (keyup.enter)="reload()" />
            <button class="secondary" (click)="reload()">Refresh</button>
          </div>
        </div>

        <table *ngIf="loans().length > 0; else emptyState">
          <thead>
            <tr>
              <th>LoanID</th>
              <th>Borrower</th>
              <th class="num">Funding</th>
              <th class="num">Repayment</th>
              <th></th>
            </tr>
          </thead>
          <tbody>
            <tr *ngFor="let loan of loans()">
              <td><code>{{ loan.loanId }}</code></td>
              <td>{{ loan.borrowerName }}</td>
              <td class="num">£{{ loan.fundingAmount | number:'1.2-2' }}</td>
              <td class="num">£{{ loan.repaymentAmount | number:'1.2-2' }}</td>
              <td><button class="danger" (click)="onDelete(loan)">Delete</button></td>
            </tr>
          </tbody>
        </table>

        <ng-template #emptyState>
          <div class="empty">
            <p *ngIf="loading()">Loading&hellip;</p>
            <p *ngIf="!loading()">No loans yet. Create one on the left.</p>
          </div>
        </ng-template>
      </div>
    </section>
  `,
  styles: [
    `
      .layout {
        display: grid;
        grid-template-columns: 320px 1fr;
        gap: 2rem;
      }
      @media (max-width: 768px) {
        .layout { grid-template-columns: 1fr; }
      }
      .form-panel, .list-panel {
        background: var(--surface);
        border-radius: var(--radius);
        padding: 1.5rem;
        box-shadow: var(--shadow);
      }
      h2 { margin: 0 0 1rem 0; font-size: 1.1rem; }
      .field { margin-bottom: 1rem; }
      form button[type="submit"] { width: 100%; margin-top: 0.5rem; }
      .filter-bar {
        display: flex;
        align-items: center;
        justify-content: space-between;
        margin-bottom: 1rem;
        gap: 1rem;
      }
      .filter-bar h2 { margin: 0; }
      .count { color: var(--fg-muted); font-weight: 400; }
      .filter-controls { display: flex; gap: 0.5rem; }
      .filter-controls input { width: 220px; }
      td.num, th.num { text-align: right; }
      code {
        font-family: ui-monospace, "SF Mono", monospace;
        font-size: 0.85em;
        color: var(--accent);
      }
    `,
  ],
})
export class LoanListComponent {
  private readonly api = inject(LoanApiService);

  readonly loans = signal<Loan[]>([]);
  readonly loading = signal(false);
  readonly creating = signal(false);
  readonly error = signal<string | null>(null);

  borrowerFilter = '';
  form: CreateLoanRequest = { borrowerName: '', fundingAmount: 0, repaymentAmount: 0 };

  constructor() {
    this.reload();
  }

  reload(): void {
    this.loading.set(true);
    this.error.set(null);
    this.api
      .list(this.borrowerFilter || undefined)
      .pipe(
        catchError((err) => {
          this.error.set(formatError(err));
          return of([] as Loan[]);
        }),
        finalize(() => this.loading.set(false))
      )
      .subscribe((loans) => this.loans.set(loans));
  }

  onCreate(): void {
    this.creating.set(true);
    this.error.set(null);
    this.api
      .create(this.form)
      .pipe(
        catchError((err) => {
          this.error.set(formatError(err));
          return of(null);
        }),
        finalize(() => this.creating.set(false))
      )
      .subscribe((loan) => {
        if (loan) {
          this.form = { borrowerName: '', fundingAmount: 0, repaymentAmount: 0 };
          this.reload();
        }
      });
  }

  onDelete(loan: Loan): void {
    this.api
      .delete(loan.loanId)
      .pipe(catchError((err) => { this.error.set(formatError(err)); return of(undefined); }))
      .subscribe(() => this.reload());
  }
}

function formatError(err: unknown): string {
  if (err && typeof err === 'object' && 'status' in err && 'message' in err) {
    return `${(err as { status: number }).status}: ${(err as { message: string }).message}`;
  }
  return 'Unexpected error contacting the API.';
}
