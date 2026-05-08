import { Injectable, inject } from '@angular/core';
import { HttpClient, HttpParams } from '@angular/common/http';
import { Observable } from 'rxjs';

import { getRuntimeConfig } from '../../runtime-config';
import { CreateLoanRequest, Loan } from './loan.model';

@Injectable({ providedIn: 'root' })
export class LoanApiService {
  private readonly http = inject(HttpClient);
  private readonly base = getRuntimeConfig().apiBaseUrl;

  list(borrowerName?: string): Observable<Loan[]> {
    let params = new HttpParams();
    if (borrowerName) params = params.set('borrowerName', borrowerName);
    return this.http.get<Loan[]>(`${this.base}/loans`, { params });
  }

  getById(loanId: string): Observable<Loan> {
    return this.http.get<Loan>(`${this.base}/loans/${encodeURIComponent(loanId)}`);
  }

  create(request: CreateLoanRequest): Observable<Loan> {
    return this.http.post<Loan>(`${this.base}/loans`, request);
  }

  delete(loanId: string): Observable<void> {
    return this.http.delete<void>(`${this.base}/loans/${encodeURIComponent(loanId)}`);
  }
}
