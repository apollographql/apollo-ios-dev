import Apollo
import ApolloAPI
import ApolloInternalTestHelpers
import Nimble
import XCTest

@testable import Apollo

class JSONRequestTests: XCTestCase {

  func test__init__givenSubscription_shouldAddMultipartAcceptHeader() {
    let subject = JSONRequest.mock(
      operation: MockSubscription.mock(),
      fetchBehavior: .NetworkOnly,
      graphQLEndpoint: TestURL.mockServer.url,
    )

    expect(try subject.toURLRequest().allHTTPHeaderFields?["Accept"])
      .to(
        equal(
          "multipart/mixed;\(MultipartResponseSubscriptionParser.protocolSpec),application/graphql-response+json,application/json"
        )
      )
  }

  func test__init__givenQuery_shouldAddMultipartAcceptHeader() {
    let subject = JSONRequest.mock(
      operation: MockQuery.mock(),
      fetchBehavior: .NetworkOnly,
      graphQLEndpoint: TestURL.mockServer.url,
    )

    expect(try subject.toURLRequest().allHTTPHeaderFields?["Accept"])
      .to(
        equal(
          "multipart/mixed;\(MultipartResponseDeferParser.protocolSpec),application/graphql-response+json,application/json"
        )
      )
  }

  func test__init__givenMutation_shouldAddMultipartAcceptHeader() {
    let subject = JSONRequest.mock(
      operation: MockQuery.mock(),
      fetchBehavior: .NetworkOnly,
      graphQLEndpoint: TestURL.mockServer.url,
    )

    expect(try subject.toURLRequest().allHTTPHeaderFields?["Accept"])
      .to(
        equal(
          "multipart/mixed;\(MultipartResponseDeferParser.protocolSpec),application/graphql-response+json,application/json"
        )
      )
  }

  func test__URLRequest__givenQuery_withGETMethod_shouldSetPreflightHeader() {
    let subject = JSONRequest.mock(
      operation: MockQuery.mock(),
      fetchBehavior: .NetworkOnly,
      graphQLEndpoint: TestURL.mockServer.url,
      useGETForQueries: true
    )

    expect(try subject.toURLRequest().allHTTPHeaderFields?["Apollo-Require-Preflight"])
      .to(equal("true"))
  }

  // MARK: - Request Body Serializer

  private final class BodyTestOperation: MockQuery<MockSelectionSet>, @unchecked Sendable {
    override class var operationName: String { "TestOperation" }
    override class var operationDocument: OperationDocument {
      .init(definition: .init("query Test"))
    }
  }

  private func makeRequest(
    variables: GraphQLOperation.Variables,
    requestBodySerializer: any JSONRequestBodySerializer = DefaultJSONRequestBodySerializer()
  ) -> JSONRequest<BodyTestOperation> {
    let operation = BodyTestOperation()
    operation.__variables = variables
    return JSONRequest(
      operation: operation,
      graphQLEndpoint: TestURL.mockServer.url,
      fetchBehavior: .NetworkOnly,
      writeResultsToCache: false,
      requestTimeout: nil,
      requestBodySerializer: requestBodySerializer
    )
  }

  func test__toURLRequest__givenDefaultSerializer__bodyIsJSONWithSortedKeys() throws {
    let subject = makeRequest(variables: ["f": "6", "c": "3", "a": "1", "e": "5", "b": "2", "d": "4"])

    let body = try XCTUnwrap(try subject.toURLRequest().httpBody)

    expect(String(decoding: body, as: UTF8.self)).to(equal(
      #"{"operationName":"TestOperation","query":"query Test","variables":{"a":"1","b":"2","c":"3","d":"4","e":"5","f":"6"}}"#
    ))
  }

  func test__toURLRequest__givenCustomSerializer__httpBodyIsSerializerOutput() throws {
    let subject = makeRequest(variables: ["a": "1"], requestBodySerializer: StubRequestBodySerializer())

    expect(try subject.toURLRequest().httpBody).to(equal(StubRequestBodySerializer.output))
  }

  func test__toURLRequest__givenOrderedScalarInInputObjectAndOrderPreservingSerializer__bodyKeepsScalarKeyOrder() throws {
    let document = OrderedDocument([("zeta", "1.0"), ("alpha", #""2""#), ("mid", "1e2")])
    let subject = makeRequest(
      variables: ["input": OrderedDocumentInput(document: document)],
      requestBodySerializer: OrderedDocumentTestSerializer()
    )

    let body = try XCTUnwrap(try subject.toURLRequest().httpBody)

    expect(String(decoding: body, as: UTF8.self)).to(equal(
      #"{"operationName":"TestOperation","query":"query Test","variables":{"input":{"document":{"zeta":1.0,"alpha":"2","mid":1e2}}}}"#
    ))
  }

  func test__orderedDocumentJSONValue__isValidJSONObject() {
    let document = OrderedDocument([("zeta", "1.0"), ("alpha", #""2""#)])

    expect(JSONSerialization.isValidJSONObject(["document": document._jsonValue])).to(beTrue())
  }

  func test__equality__givenDifferentSerializerTypes__requestsAreNotEqual() {
    let defaultRequest = makeRequest(variables: ["a": "1"])
    var customRequest = makeRequest(variables: ["a": "1"], requestBodySerializer: StubRequestBodySerializer())
    customRequest.operation = defaultRequest.operation

    expect(customRequest).toNot(equal(defaultRequest))
  }

  func test__equality__givenSameSerializerType__requestsAreEqual() {
    let first = makeRequest(variables: ["a": "1"], requestBodySerializer: StubRequestBodySerializer())
    var second = makeRequest(variables: ["a": "1"], requestBodySerializer: StubRequestBodySerializer())
    second.operation = first.operation

    expect(second).to(equal(first))
  }

}
