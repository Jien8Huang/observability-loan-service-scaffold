export interface Loan {
  loanId: string;
  borrowerName: string;
  repaymentAmount: number;
  fundingAmount: number;
}

export interface CreateLoanRequest {
  borrowerName: string;
  repaymentAmount: number;
  fundingAmount: number;
  loanId?: string;
}
