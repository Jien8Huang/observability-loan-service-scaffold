using System.Net;
using System.Net.Http.Json;
using FluentAssertions;
using Microsoft.AspNetCore.Mvc.Testing;
using YouLend.LoanApi.Models;
using Xunit;

namespace YouLend.LoanApi.Tests;

/// <summary>
/// Endpoint integration tests using <see cref="WebApplicationFactory{TEntryPoint}"/>.
/// These exercise routing, model binding, validation, and the in-memory store wiring
/// — but intentionally do NOT verify the trace↔log correlation pipeline (that's an
/// end-to-end concern verified manually against the deployed Datadog instance per
/// plan unit U10/U11).
/// </summary>
public class LoanEndpointsTests : IClassFixture<WebApplicationFactory<Program>>
{
    private readonly WebApplicationFactory<Program> _factory;

    public LoanEndpointsTests(WebApplicationFactory<Program> factory)
    {
        _factory = factory;
    }

    [Fact]
    public async Task Health_returns_ok()
    {
        var client = _factory.CreateClient();

        var response = await client.GetAsync("/health");

        response.StatusCode.Should().Be(HttpStatusCode.OK);
    }

    [Fact]
    public async Task Post_then_Get_roundtrip_returns_same_loan()
    {
        var client = _factory.CreateClient();

        var create = await client.PostAsJsonAsync("/loans", new CreateLoanRequest(
            BorrowerName: "Roundtrip Co",
            RepaymentAmount: 220m,
            FundingAmount: 200m));

        create.StatusCode.Should().Be(HttpStatusCode.Created);
        create.Headers.Location.Should().NotBeNull();

        var loan = await create.Content.ReadFromJsonAsync<Loan>();
        loan!.LoanId.Should().NotBeNullOrEmpty();

        var get = await client.GetFromJsonAsync<Loan>($"/loans/{loan.LoanId}");
        get.Should().BeEquivalentTo(loan);
    }

    [Fact]
    public async Task Post_with_missing_borrower_name_returns_400_problem_details()
    {
        var client = _factory.CreateClient();

        var response = await client.PostAsJsonAsync("/loans", new
        {
            RepaymentAmount = 100m,
            FundingAmount = 90m,
        });

        response.StatusCode.Should().Be(HttpStatusCode.BadRequest);
    }

    [Fact]
    public async Task Get_unknown_id_returns_404()
    {
        var client = _factory.CreateClient();

        var response = await client.GetAsync("/loans/does-not-exist");

        response.StatusCode.Should().Be(HttpStatusCode.NotFound);
    }

    [Fact]
    public async Task Delete_unknown_id_returns_204_idempotent()
    {
        var client = _factory.CreateClient();

        var response = await client.DeleteAsync("/loans/never-existed");

        response.StatusCode.Should().Be(HttpStatusCode.NoContent);
    }

    [Fact]
    public async Task GetByBorrowerName_returns_only_matching_loans()
    {
        var client = _factory.CreateClient();

        await client.PostAsJsonAsync("/loans", new CreateLoanRequest("FilterCo", 110m, 100m, "filterco-1"));
        await client.PostAsJsonAsync("/loans", new CreateLoanRequest("FilterCo", 220m, 200m, "filterco-2"));
        await client.PostAsJsonAsync("/loans", new CreateLoanRequest("OtherCo", 330m, 300m, "otherco-1"));

        var loans = await client.GetFromJsonAsync<List<Loan>>("/loans?borrowerName=FilterCo");

        loans.Should().NotBeNull();
        loans!.Should().HaveCount(2);
        loans.Should().OnlyContain(l => l.BorrowerName == "FilterCo");
    }

    [Fact]
    public async Task Post_with_duplicate_LoanId_returns_409()
    {
        var client = _factory.CreateClient();

        await client.PostAsJsonAsync("/loans", new CreateLoanRequest("DupCo", 110m, 100m, "dup-id"));
        var dup = await client.PostAsJsonAsync("/loans", new CreateLoanRequest("DupCo", 220m, 200m, "dup-id"));

        dup.StatusCode.Should().Be(HttpStatusCode.Conflict);
    }
}
