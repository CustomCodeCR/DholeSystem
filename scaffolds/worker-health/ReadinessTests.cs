using Dhole.WorkerHealth;
using Microsoft.Extensions.DependencyInjection;

static void Assert(bool value, string message)
{
    if (!value) throw new InvalidOperationException(message);
}

var services = new ServiceCollection();
services.AddLogging();
WorkerReadiness.Install(services, "auth-workers");
Assert(WorkerReadiness.Evaluate().Count == 0, "No fabricated checks");
WorkerReadiness.Require("outbox", 120);
Assert(WorkerReadiness.Evaluate()["outbox"] == "starting", "No successful cycle yet");
WorkerReadiness.Record("outbox", true);
Assert(WorkerReadiness.Evaluate()["outbox"] == "ready", "Real cycle success");
WorkerReadiness.Record("outbox", false);
Assert(WorkerReadiness.Evaluate()["outbox"] == "failed", "Failure must supersede success");
var returned = await WorkerReadiness.ObserveAsync("outbox", () => Task.FromResult(0), count => count == 0, CancellationToken.None);
Assert(returned == 0 && WorkerReadiness.Evaluate()["outbox"] == "ready", "Successful idle cycle recovers");
try
{
    await WorkerReadiness.ObserveAsync<int>("outbox", () => Task.FromException<int>(new IOException()), _ => true, CancellationToken.None);
    throw new InvalidOperationException("Expected original exception");
}
catch (IOException) { }
Assert(WorkerReadiness.Evaluate()["outbox"] == "failed", "Original failure preserved");
services.AddScoped<ISample, Sample>();
WorkerReadiness.DecorateScoped<ISample>(services, inner => new Decorated(inner));
using var provider = services.BuildServiceProvider();
using var scope = provider.CreateScope();
Assert(scope.ServiceProvider.GetRequiredService<ISample>().Value == 8, "Scoped decorator retains implementation");
Console.WriteLine("PASS functional worker readiness contract");

interface ISample { int Value { get; } }
sealed class Sample : ISample { public int Value => 7; }
sealed class Decorated(ISample inner) : ISample { public int Value => inner.Value + 1; }
