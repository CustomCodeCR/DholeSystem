using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace Dhole.Integrations.Core;

public sealed record Subscription(Guid Id, string Provider, string Product, bool Enabled);
public sealed record AuthenticatedSubscription(Guid Id, string Provider, string Product);
public sealed record Receipt(Guid Id, Guid SubscriptionId, string DeliveryKey, string PayloadSha256,
    byte[] Payload, DateTimeOffset ReceivedAt);
public enum ReceiptResult { Accepted, Duplicate, Conflict }
public interface IWebhookReceiptStore
{
    // One database transaction must insert receipt and outbox; duplicate has no outbox.
    Task<ReceiptResult> SaveAsync(Receipt receipt, CancellationToken cancellationToken);
}
public interface IProviderDeliveryIdentity
{
    // Only trusted product-specific adapters may identify a provider delivery.
    string? ExtractDeliveryId(JsonElement payload);
}
public sealed class WebhookReceiver(IWebhookReceiptStore store, TimeProvider clock)
{
    public const int MaxPayloadBytes = 1024 * 1024;

    // Authentication occurs at the boundary before calling this class. Never derive
    // authenticated subscription identity from request headers or body alone.
    public async Task<ReceiptResult> ReceiveAsync(Subscription subscription,
        AuthenticatedSubscription principal, ReadOnlyMemory<byte> rawBody,
        IProviderDeliveryIdentity adapter, CancellationToken cancellationToken = default)
    {
        if (!subscription.Enabled || subscription.Id == Guid.Empty ||
            subscription.Id != principal.Id ||
            !string.Equals(subscription.Provider, principal.Provider, StringComparison.Ordinal) ||
            !string.Equals(subscription.Product, principal.Product, StringComparison.Ordinal))
            throw new UnauthorizedAccessException("Subscription not authorized.");

        if (rawBody.Length is 0 or > MaxPayloadBytes)
            throw new ArgumentOutOfRangeException(nameof(rawBody));

        // Take ownership before parsing/hashing and before asynchronous persistence.
        var body = rawBody.ToArray();
        using var document = JsonDocument.Parse(body, new JsonDocumentOptions { MaxDepth = 64 });
        if (document.RootElement.ValueKind is not (JsonValueKind.Object or JsonValueKind.Array))
            throw new JsonException("Expected a JSON object or array.");
        var hash = Convert.ToHexString(SHA256.HashData(body)).ToLowerInvariant();
        var providerId = adapter.ExtractDeliveryId(document.RootElement);
        if (providerId is { Length: > 512 })
            throw new JsonException("Provider delivery ID too long.");
        var key = string.IsNullOrWhiteSpace(providerId)
            ? "body:" + hash
            : "id:" + Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(providerId))).ToLowerInvariant();

        return await store.SaveAsync(new Receipt(Guid.NewGuid(), subscription.Id, key, hash,
            body, clock.GetUtcNow()), cancellationToken);
    }
}

// Generic cryptographic primitive only. A provider adapter MUST define the precise
// signed bytes, signature encoding, timestamp format and replay policy separately.
public static class HmacVerifier
{
    public static bool VerifySha256(ReadOnlySpan<byte> secret, ReadOnlySpan<byte> signedBytes,
        ReadOnlySpan<byte> suppliedSignature)
    {
        if (secret.Length < 32 || suppliedSignature.Length != 32) return false;
        Span<byte> expected = stackalloc byte[32];
        try
        {
            HMACSHA256.HashData(secret, signedBytes, expected);
            return CryptographicOperations.FixedTimeEquals(expected, suppliedSignature);
        }
        finally { CryptographicOperations.ZeroMemory(expected); }
    }
}
