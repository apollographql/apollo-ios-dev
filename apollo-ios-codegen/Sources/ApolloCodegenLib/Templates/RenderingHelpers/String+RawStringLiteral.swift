extension String {
  /// Renders the string as a Swift raw string literal, using the fewest `#` delimiters that
  /// keep the contents from terminating the literal or being read as an escape sequence.
  func renderedAsRawStringLiteral() -> String {
    var delimiter = "#"
    while contains("\"\(delimiter)") || contains("\\\(delimiter)") {
      delimiter += "#"
    }
    return "\(delimiter)\"\(self)\"\(delimiter)"
  }
}
