import Foundation
@_spi(Internal) import ApolloAPI

/// A type that writes the JSON body of a GraphQL request as `Data`.
///
/// ``JSONRequest`` uses it for the `POST` body, and ``UploadRequest`` uses it for the `operations` part of a
/// multipart upload. Supply one to ``RequestChainNetworkTransport`` to control how the body is written, for example to
/// write the keys of a custom scalar in a specific order.
///
/// The default, ``DefaultJSONRequestBodySerializer``, sorts the keys of every object. This gives a stable body for
/// Automatic Persisted Queries and for tests.
///
/// ## Values of custom scalars
/// The `body` contains the `_jsonValue` of each custom scalar without change. Every value in the `body` must be valid
/// for `JSONSerialization` (see `JSONSerialization.isValidJSONObject(_:)`), because other writers that this type does
/// not replace also receive the same values:
///  - the query string of a `GET` request: a query when ``JSONRequest/useGETForQueries`` is `true`, and the retry of
///    an Automatic Persisted Query when ``AutoPersistedQueryConfiguration/useGETForPersistedQueryRetry`` is `true`
///  - the `ApolloWebSocket` transport
///  - the normalized cache, when a custom scalar is written to it
///
/// To keep the key order of a JSON-object custom scalar, give the scalar a `_jsonValue` that holds the order in
/// Foundation types, for example `["$orderedObject": [["b", "1.0"], ["a", "\"x\""]]]` (each value is its raw JSON
/// text), and write that value as one JSON object in this serializer. The writers in the list above send or store
/// that value as it is. Thus, on a `GET` request or on the `ApolloWebSocket` transport, the server gets the
/// `$orderedObject` pair form as the variable value, not the JSON object.
public protocol JSONRequestBodySerializer: Sendable {

  /// Writes the JSON body of a GraphQL request.
  ///
  /// - Parameter body: The request body, as created by the ``JSONRequestBodyCreator`` of the request.
  /// - Returns: The JSON `Data` to send.
  func serialize(body: JSONObject) throws -> Data
}

/// The default ``JSONRequestBodySerializer``. It writes the body with `JSONSerialization` and sorts the keys of every
/// object.
public struct DefaultJSONRequestBodySerializer: JSONRequestBodySerializer {

  public init() {}

  public func serialize(body: JSONObject) throws -> Data {
    try JSONSerializationFormat.serialize(value: body)
  }
}
