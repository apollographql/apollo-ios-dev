@_spi(Execution) @_spi(Unsafe) @_spi(Internal) import ApolloAPI
import Apollo
import Foundation

struct OrderedDocument: CustomScalarType, Hashable {
  static let orderedObjectKey = "$orderedObject"

  struct Entry: Hashable {
    let key: String
    let value: String
  }

  let entries: [Entry]

  var keys: [String] { entries.map(\.key) }

  init(_ entries: [(String, String)]) {
    self.entries = entries.map { Entry(key: $0.0, value: $0.1) }
  }

  init(_jsonValue value: JSONValue) throws {
    guard
      let object = value as? JSONObject,
      let pairs = object[Self.orderedObjectKey] as? [JSONValue]
    else {
      throw JSONDecodingError.couldNotConvert(value: value, to: OrderedDocument.self)
    }

    self.entries = try pairs.map { pair in
      guard
        let pair = pair as? [JSONValue],
        pair.count == 2,
        let key = pair[0] as? String,
        let value = pair[1] as? String
      else {
        throw JSONDecodingError.couldNotConvert(value: value, to: OrderedDocument.self)
      }
      return Entry(key: key, value: value)
    }
  }

  var _jsonValue: JSONValue {
    [Self.orderedObjectKey: entries.map { [$0.key, $0.value] }]
  }
}

struct OrderedDocumentInput: InputObject {
  private(set) var __data: InputDict

  init(_ data: InputDict) {
    __data = data
  }

  init(document: OrderedDocument) {
    __data = InputDict(["document": document])
  }
}

struct OrderedDocumentTestSerializer: JSONRequestBodySerializer {

  func serialize(body: JSONObject) throws -> Data {
    Data(try write(body).utf8)
  }

  private func write(_ value: Any) throws -> String {
    switch value {
    case let object as JSONObject:
      if object.count == 1, let pairs = object[OrderedDocument.orderedObjectKey] as? [[String]] {
        let members = try pairs.map { "\(try write($0[0])):\(try write($0[1]))" }
        return "{\(members.joined(separator: ","))}"
      }
      let members = try object.keys.sorted().map { "\(try write($0)):\(try write(object[$0]!))" }
      return "{\(members.joined(separator: ","))}"

    case let list as [Any]:
      return "[\(try list.map(write).joined(separator: ","))]"

    default:
      let data = try JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed])
      return String(decoding: data, as: UTF8.self)
    }
  }
}

/// Input constraint: the object at `responseKey` must be flat, with string keys and string values.
struct OrderedDocumentTestDeserializer: JSONResponseDeserializer {
  let responseKey: String

  func deserialize(data: Data) throws -> JSONObject {
    var text = String(decoding: data, as: UTF8.self)
    guard
      let keyRange = text.range(of: "\"\(responseKey)\""),
      let open = text[keyRange.upperBound...].firstIndex(of: "{"),
      let close = text[open...].firstIndex(of: "}")
    else {
      return try DefaultJSONResponseDeserializer().deserialize(data: data)
    }

    let objectText = String(text[open...close])
    let values = try JSONSerialization.jsonObject(with: Data(objectText.utf8)) as! [String: String]
    let pairs = keyOrder(in: objectText).map { [$0, values[$0]!] }
    let pairsText = String(decoding: try JSONSerialization.data(withJSONObject: pairs), as: UTF8.self)
    text.replaceSubrange(open...close, with: "{\"\(OrderedDocument.orderedObjectKey)\":\(pairsText)}")

    return try DefaultJSONResponseDeserializer().deserialize(data: Data(text.utf8))
  }

  private func keyOrder(in objectText: String) -> [String] {
    let text = objectText as NSString
    let keyPattern = try! NSRegularExpression(pattern: #""([^"]*)"\s*:"#)
    return keyPattern
      .matches(in: objectText, range: NSRange(location: 0, length: text.length))
      .map { text.substring(with: $0.range(at: 1)) }
  }
}

struct StubRequestBodySerializer: JSONRequestBodySerializer {
  static let output = Data("stub-request-body".utf8)

  func serialize(body: JSONObject) throws -> Data {
    Self.output
  }
}

struct StubResponseDeserializer: JSONResponseDeserializer {
  let object: JSONObject

  func deserialize(data: Data) throws -> JSONObject {
    object
  }
}
