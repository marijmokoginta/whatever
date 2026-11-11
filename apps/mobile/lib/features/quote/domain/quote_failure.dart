/// Error taxonomy shared by the network layer and the fetch service
/// (CONTRACTS §4). The presentation layer maps each kind to actionable copy.
enum QuoteFailureKind {
  missingKey,
  invalidKey,
  rateLimited,
  network,
  invalidPayload,
}

class QuoteFailure implements Exception {
  const QuoteFailure(this.kind, [this.detail]);

  final QuoteFailureKind kind;
  final String? detail;

  @override
  String toString() => 'QuoteFailure(${kind.name})';
}
