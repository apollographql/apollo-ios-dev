import Foundation
import ApolloAPI

/// A type that reads the JSON `Data` of a GraphQL response into a ``JSONObject``.
///
/// ``JSONResponseParser`` uses it for a single HTTP response and for each part of a multipart HTTP response. The
/// `ApolloWebSocket` transport does not use it. Supply one to
/// ``JSONResponseParsingInterceptor/init(deserializer:)`` to control how the response is read, for example to keep the
/// key order of a custom scalar.
///
/// The default, ``DefaultJSONResponseDeserializer``, reads the data with `JSONSerialization`.
///
/// ## Values of custom scalars
/// The executor gives the value at the position of a custom scalar field, without change, to the `init(_jsonValue:)`
/// of that scalar. Then the normalized cache stores the value. Thus:
///  - Each object that a selection set reads must be a ``JSONObject``.
///  - Every value must be valid for `JSONSerialization` (see `JSONSerialization.isValidJSONObject(_:)`), because
///    `SQLiteNormalizedCache` writes the values with `JSONSerialization`.
///
/// To keep the key order of a JSON-object custom scalar, read that object into a value that holds the order in
/// Foundation types, for example `["$orderedObject": [["b", 1], ["a", 2]]]`, and read that value in the
/// `init(_jsonValue:)` of the scalar. To write back a value with the same text, keep the raw JSON text of each value,
/// for example `["$orderedObject": [["b", "1.0"], ["a", "\"x\""]]]`, because `JSONSerialization` changes the text of
/// numbers (`1.0` becomes `1`). The deserializer gets only the response data, so it must find the object by its
/// response key. A field with an alias has a different response key.
public protocol JSONResponseDeserializer: Sendable {

  /// Reads the JSON `Data` of a GraphQL response, or of one part of a multipart response.
  ///
  /// - Parameter data: The JSON data to read. It can be a slice of a larger `Data`, so its `startIndex` can be other
  ///   than `0`. Use indices from `data.startIndex`, not `data[0]`.
  /// - Returns: The top-level JSON object.
  func deserialize(data: Data) throws -> JSONObject
}

/// The default ``JSONResponseDeserializer``. It reads the data with `JSONSerialization`.
public struct DefaultJSONResponseDeserializer: JSONResponseDeserializer {

  public init() {}

  public func deserialize(data: Data) throws -> JSONObject {
    try JSONSerializationFormat.deserialize(data: data)
  }
}
