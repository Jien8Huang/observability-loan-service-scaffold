using System.Collections.Concurrent;
using YouLend.LoanApi.Models;

namespace YouLend.LoanApi.Stores;

public interface ILoanStore
{
    AddResult Add(Loan loan);
    Loan? GetById(string loanId);
    IReadOnlyList<Loan> GetByBorrowerName(string borrowerName);
    IReadOnlyList<Loan> GetAll();
    bool Delete(string loanId);
    int Count { get; }
}

public enum AddResult { Created, Conflict }

/// <summary>
/// Thread-safe in-memory loan store. State is lost on process restart by design
/// (per take-home brief bonus 2 — "data only exists whilst the API is running").
/// </summary>
public sealed class InMemoryLoanStore : ILoanStore
{
    private readonly ConcurrentDictionary<string, Loan> _loans = new(StringComparer.Ordinal);

    public AddResult Add(Loan loan)
        => _loans.TryAdd(loan.LoanId, loan) ? AddResult.Created : AddResult.Conflict;

    public Loan? GetById(string loanId)
        => _loans.TryGetValue(loanId, out var loan) ? loan : null;

    public IReadOnlyList<Loan> GetByBorrowerName(string borrowerName)
        => _loans.Values
            .Where(l => string.Equals(l.BorrowerName, borrowerName, StringComparison.OrdinalIgnoreCase))
            .ToArray();

    public IReadOnlyList<Loan> GetAll()
        => _loans.Values.ToArray();

    public bool Delete(string loanId)
        => _loans.TryRemove(loanId, out _);

    public int Count => _loans.Count;
}
