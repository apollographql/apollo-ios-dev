@_spi(Internal) import ApolloAPI

struct BaseResponseExecutionHandler: Sendable {

  let responseBody: JSONObject
  let rootKey: CacheReference
  let variables: GraphQLOperation.Variables?

  init(
    responseBody: JSONObject,
    rootKey: CacheReference,
    variables: GraphQLOperation.Variables?
  ) {
    self.responseBody = try! JSONObject(_jsonValue: responseBody as JSONValue)
    self.rootKey = rootKey
    self.variables = variables
  }

  /// Executes on the `data` of the response.
  ///
  /// The `selectionSet` is the operation's root selection set for an entire or partial (initial) response, or a deferred
  /// selection set for incremental response data.
  func execute<Accumulator: GraphQLResultAccumulator>(
    selectionSet: any SelectionSet.Type,
    schema: any SchemaMetadata.Type,
    with accumulator: Accumulator
  ) async throws -> Accumulator.FinalResult? {
    guard let dataEntry = responseBody["data"] as? JSONObject else {
      return nil
    }

    return try await executor.execute(
      selectionSet: selectionSet,
      on: dataEntry,
      withRootCacheReference: rootKey,
      variables: variables,
      schema: schema,
      accumulator: accumulator
    )
  }

  var executor: GraphQLExecutor<NetworkResponseExecutionSource> {
    GraphQLExecutor(executionSource: NetworkResponseExecutionSource())
  }

  func parseErrors() -> [GraphQLError]? {
    guard let errorsEntry = self.responseBody["errors"] as? [JSONObject] else {
      return nil
    }

    return errorsEntry.map {
      GraphQLError($0)
    }
  }

  func parseExtensions() -> JSONObject? {
    return self.responseBody["extensions"] as? JSONObject
  }
}
