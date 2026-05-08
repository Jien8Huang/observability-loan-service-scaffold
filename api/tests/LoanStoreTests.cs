using FluentAssertions;
using YouLend.LoanApi.Models;
using YouLend.LoanApi.Stores;
using Xunit;

namespace YouLend.LoanApi.Tests;

public class LoanStoreTests
{
    private static Loan MakeLoan(string id = "L1", string borrower = "Acme", decimal repay = 110m, decimal fund = 100m)
        => new(id, borrower, repay, fund);

    [Fact]
    public void Add_then_GetById_returns_same_loan()
    {
        var store = new InMemoryLoanStore();
        var loan = MakeLoan();

        store.Add(loan).Should().Be(AddResult.Created);
        store.GetById(loan.LoanId).Should().Be(loan);
    }

    [Fact]
    public void GetByBorrowerName_returns_all_matches_for_same_borrower()
    {
        var store = new InMemoryLoanStore();
        store.Add(MakeLoan(id: "L1", borrower: "Acme Co"));
        store.Add(MakeLoan(id: "L2", borrower: "Acme Co"));
        store.Add(MakeLoan(id: "L3", borrower: "Other Inc"));

        var matches = store.GetByBorrowerName("Acme Co");

        matches.Should().HaveCount(2);
        matches.Select(l => l.LoanId).Should().BeEquivalentTo(new[] { "L1", "L2" });
    }

    [Fact]
    public void GetByBorrowerName_is_case_insensitive()
    {
        var store = new InMemoryLoanStore();
        store.Add(MakeLoan(id: "L1", borrower: "Acme Co"));

        store.GetByBorrowerName("acme co").Should().HaveCount(1);
    }

    [Fact]
    public void GetById_unknown_returns_null()
    {
        var store = new InMemoryLoanStore();
        store.GetById("does-not-exist").Should().BeNull();
    }

    [Fact]
    public void Delete_unknown_id_is_idempotent_and_returns_false()
    {
        var store = new InMemoryLoanStore();
        store.Delete("does-not-exist").Should().BeFalse();
    }

    [Fact]
    public void Add_with_duplicate_LoanId_returns_Conflict()
    {
        var store = new InMemoryLoanStore();
        store.Add(MakeLoan(id: "L1", borrower: "First"));

        var second = store.Add(MakeLoan(id: "L1", borrower: "Second"));

        second.Should().Be(AddResult.Conflict);
        store.GetById("L1")!.BorrowerName.Should().Be("First", "first writer wins");
    }

    [Fact]
    public void GetAll_returns_every_added_loan()
    {
        var store = new InMemoryLoanStore();
        store.Add(MakeLoan(id: "L1"));
        store.Add(MakeLoan(id: "L2"));
        store.Add(MakeLoan(id: "L3"));

        store.GetAll().Should().HaveCount(3);
        store.Count.Should().Be(3);
    }

    [Fact]
    public void Delete_existing_id_removes_loan()
    {
        var store = new InMemoryLoanStore();
        store.Add(MakeLoan(id: "L1"));

        store.Delete("L1").Should().BeTrue();
        store.GetById("L1").Should().BeNull();
        store.Count.Should().Be(0);
    }
}
