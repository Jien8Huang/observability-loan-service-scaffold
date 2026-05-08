using System.ComponentModel.DataAnnotations;

namespace YouLend.LoanApi.Models;

/// <summary>
/// A loan record. Immutable; updates create a replacement.
/// </summary>
public sealed record Loan(
    string LoanId,
    string BorrowerName,
    decimal RepaymentAmount,
    decimal FundingAmount);

/// <summary>
/// Request payload for creating a loan. <see cref="LoanId"/> is server-assigned if omitted.
/// </summary>
public sealed record CreateLoanRequest(
    [property: Required, MinLength(1)] string BorrowerName,
    [property: Range(0.01, 1_000_000_000)] decimal RepaymentAmount,
    [property: Range(0.01, 1_000_000_000)] decimal FundingAmount,
    string? LoanId = null);
