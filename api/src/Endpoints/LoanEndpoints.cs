using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.AspNetCore.Mvc;
using YouLend.LoanApi.Models;
using YouLend.LoanApi.Stores;
using System.ComponentModel.DataAnnotations;

namespace YouLend.LoanApi.Endpoints;

public static class LoanEndpoints
{
    public static IEndpointRouteBuilder MapLoanEndpoints(this IEndpointRouteBuilder app)
    {
        var group = app.MapGroup("/loans").WithTags("Loans");

        group.MapPost("/", CreateLoan)
            .WithName("CreateLoan")
            .WithSummary("Add a loan")
            .Produces<Loan>(StatusCodes.Status201Created)
            .ProducesValidationProblem()
            .ProducesProblem(StatusCodes.Status409Conflict);

        group.MapGet("/", ListLoans)
            .WithName("ListLoans")
            .WithSummary("List all loans, or filter by borrower name")
            .Produces<IEnumerable<Loan>>();

        group.MapGet("/{loanId}", GetLoanById)
            .WithName("GetLoanById")
            .WithSummary("Get a loan by LoanID")
            .Produces<Loan>()
            .Produces(StatusCodes.Status404NotFound);

        group.MapDelete("/{loanId}", DeleteLoan)
            .WithName("DeleteLoan")
            .WithSummary("Delete a loan by LoanID (idempotent)")
            .Produces(StatusCodes.Status204NoContent);

        return app;
    }

    private static Results<Created<Loan>, ValidationProblem, Conflict<ProblemDetails>> CreateLoan(
        CreateLoanRequest request,
        ILoanStore store,
        ILogger<Loan> logger)
    {
        var validationResults = new List<ValidationResult>();
        if (!Validator.TryValidateObject(request, new ValidationContext(request), validationResults, validateAllProperties: true))
        {
            var errors = validationResults
                .GroupBy(r => r.MemberNames.FirstOrDefault() ?? string.Empty)
                .ToDictionary(
                    g => string.IsNullOrWhiteSpace(g.Key) ? "request" : g.Key,
                    g => g.Select(r => r.ErrorMessage ?? "Invalid value").ToArray());

            return TypedResults.ValidationProblem(errors);
        }

        var loanId = string.IsNullOrWhiteSpace(request.LoanId)
            ? Guid.NewGuid().ToString("N")
            : request.LoanId;

        var loan = new Loan(loanId, request.BorrowerName, request.RepaymentAmount, request.FundingAmount);

        var result = store.Add(loan);
        if (result == AddResult.Conflict)
        {
            logger.LogWarning("loan_create_conflict {LoanId} {BorrowerName}", loan.LoanId, loan.BorrowerName);
            return TypedResults.Conflict(new ProblemDetails
            {
                Title = "Loan already exists",
                Detail = $"A loan with id '{loanId}' already exists.",
                Status = StatusCodes.Status409Conflict,
            });
        }

        logger.LogInformation("loan_created {LoanId} {BorrowerName} {FundingAmount}",
            loan.LoanId, loan.BorrowerName, loan.FundingAmount);

        return TypedResults.Created($"/loans/{loanId}", loan);
    }

    private static Ok<IReadOnlyList<Loan>> ListLoans(
        ILoanStore store,
        ILogger<Loan> logger,
        [FromQuery] string? borrowerName = null)
    {
        var loans = string.IsNullOrWhiteSpace(borrowerName)
            ? store.GetAll()
            : store.GetByBorrowerName(borrowerName);

        logger.LogInformation("loans_listed {Count} {BorrowerFilter}", loans.Count, borrowerName ?? "<all>");
        return TypedResults.Ok(loans);
    }

    private static Results<Ok<Loan>, NotFound> GetLoanById(string loanId, ILoanStore store, ILogger<Loan> logger)
    {
        var loan = store.GetById(loanId);
        if (loan is null)
        {
            logger.LogInformation("loan_not_found {LoanId}", loanId);
            return TypedResults.NotFound();
        }

        return TypedResults.Ok(loan);
    }

    private static NoContent DeleteLoan(string loanId, ILoanStore store, ILogger<Loan> logger)
    {
        var existed = store.Delete(loanId);
        logger.LogInformation("loan_deleted {LoanId} {Existed}", loanId, existed);
        return TypedResults.NoContent();
    }
}
