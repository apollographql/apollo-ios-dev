
import {
  compileDocument,
  parseOperationDocument,
  loadSchemaFromSources,
} from "../index"
import {
  CompilationResult
} from "../compiler/index"
import {
  Source,
  GraphQLSchema,
  DocumentNode
} from "graphql";
import { emptyValidationOptions } from "../__testUtils__/validationHelpers";

describe("given schema", () => {
  const schemaSDL: string =
`type Query {
  allAnimals: [Animal!]
}

interface Animal {
  species: String!
  friend: Animal!
}

interface Pet {
  name: String!
}
`;

  const schema: GraphQLSchema = loadSchemaFromSources([new Source(schemaSDL, "Test Schema", { line: 1, column: 1 })]);

  describe("given query not including __typename fields", () => {
    const documentString: string =
`query Test {
  allAnimals {
    species
    ... on Pet {
      name
    }
  }
}`;

    const document: DocumentNode = parseOperationDocument(
      new Source(documentString, "Test Query", { line: 1, column: 1 })
    );

    describe("compile document", () => {
      const compilationResult: CompilationResult = compileDocument(schema, document, false, false, false, emptyValidationOptions);

      it("operation definition should have source including __typename field.", () => {
        const operation = compilationResult.operations[0];

        const expected: string =
`query Test {
  allAnimals {
    __typename
    species
    ... on Pet {
      name
    }
  }
}`;

        expect(operation.source).toEqual(expected);
      });
    });

    describe("compile document for legacy compatible safelisting", () => {
      const compilationResult: CompilationResult = compileDocument(schema, document, true, false, false, emptyValidationOptions);

      it("operation definition should have source including __typename field in each selection set.", () => {
        const operation = compilationResult.operations[0];

        const expected: string =
`query Test {
  allAnimals {
    __typename
    species
    ... on Pet {
      __typename
      name
    }
  }
}`;

        expect(operation.source).toEqual(expected);
      });
    });
  });


  describe("given query including __typename field with directive", () => {
    const documentString: string =
`query Test {
  allAnimals {
    __typename @include(if: true)
    species
    ... on Pet {
      name
    }
  }
}`;

    const document: DocumentNode = parseOperationDocument(
      new Source(documentString, "Test Query", { line: 1, column: 1 })
    );

    it("operation definition should have source including __typename field with no directives.", () => {
      const compilationResult: CompilationResult = compileDocument(schema, document, false, false, false, emptyValidationOptions);
      const operation = compilationResult.operations[0];

      const expected: string =
`query Test {
  allAnimals {
    __typename
    species
    ... on Pet {
      name
    }
  }
}`;

      expect(operation.source).toEqual(expected);
    });
  });

  describe("given query with local cache mutation directive", () => {
    const documentString: string =
`query Test @apollo_client_ios_localCacheMutation {
  allAnimals {
    species
    ... on Pet {
      name
    }
  }
}`;

    const document: DocumentNode = parseOperationDocument(
      new Source(documentString, "Test Query", { line: 1, column: 1 })
    );

    it("operation definition should have source not including local cache mutation directive.", () => {
      const compilationResult: CompilationResult = compileDocument(schema, document, false, false, false, emptyValidationOptions);
      const operation = compilationResult.operations[0];

      const expected: string =
`query Test {
  allAnimals {
    __typename
    species
    ... on Pet {
      name
    }
  }
}`;

      expect(operation.source).toEqual(expected);
    });
  });

  describe("given query with import directive", () => {
    const documentString: string =
`query Test @import(module: "MyModuleName") {
  allAnimals {
    species
    ... on Pet {
      name
    }
  }
}`;

    const document: DocumentNode = parseOperationDocument(
      new Source(documentString, "Test Query", { line: 1, column: 1 })
    );

    it("operation definition should have source not including import directive.", () => {
      const compilationResult: CompilationResult = compileDocument(schema, document, false, false, false, emptyValidationOptions);
      const operation = compilationResult.operations[0];

      const expected: string =
`query Test {
  allAnimals {
    __typename
    species
    ... on Pet {
      name
    }
  }
}`;

      expect(operation.source).toEqual(expected);
    });
  });

  describe("given fragment not including __typename field", () => {
    const documentString: string =
`fragment Test on Animal {
  species
}`;

    const document: DocumentNode = parseOperationDocument(
      new Source(documentString, "Test Fragment", { line: 1, column: 1 })
    );

    it("fragment definition should have source including __typename field.", () => {
      const compilationResult: CompilationResult = compileDocument(schema, document, false, false, false, emptyValidationOptions);
      const fragment = compilationResult.fragments[0];

      const expected: string =
`fragment Test on Animal {
  __typename
  species
}`;

      expect(fragment.source).toEqual(expected);
    });
  });
});

describe("given schema with string arguments", () => {
  const schemaSDL: string =
`type Query {
  search(text: String!): String
}
`;

  const schema: GraphQLSchema = loadSchemaFromSources([new Source(schemaSDL, "Test Schema", { line: 1, column: 1 })]);

  describe("given query with multi-line block string argument", () => {
    const documentString: string =
`query Test {
  search(text: """
    line one
      line two
  """)
}`;

    const document: DocumentNode = parseOperationDocument(
      new Source(documentString, "Test Query", { line: 1, column: 1 })
    );

    it("operation definition should have source with block string converted to escaped string.", () => {
      const compilationResult: CompilationResult = compileDocument(schema, document, false, false, false, emptyValidationOptions);
      const operation = compilationResult.operations[0];

      const expected: string =
`query Test {
  search(text: "line one\\n  line two")
}`;

      expect(operation.source).toEqual(expected);
    });
  });

  describe("given query with block string argument containing quotes and backslashes", () => {
    const documentString: string =
`query Test {
  search(text: """say "hi" from C:\\path""")
}`;

    const document: DocumentNode = parseOperationDocument(
      new Source(documentString, "Test Query", { line: 1, column: 1 })
    );

    it("operation definition should have source with block string converted to escaped string.", () => {
      const compilationResult: CompilationResult = compileDocument(schema, document, false, false, false, emptyValidationOptions);
      const operation = compilationResult.operations[0];

      const expected: string =
`query Test {
  search(text: "say \\"hi\\" from C:\\\\path")
}`;

      expect(operation.source).toEqual(expected);
    });
  });

});

describe("given minifyOperationSource enabled", () => {
  const schemaSDL: string =
`type Query {
  allAnimals: [Animal!]
  search(text: String!): String
}

interface Animal {
  species: String!
}

type Dog implements Animal {
  species: String!
}
`;

  const schema: GraphQLSchema = loadSchemaFromSources([new Source(schemaSDL, "Minify Schema", { line: 1, column: 1 })]);

  const documentString: string =
`query Test {
  allAnimals {
    species
  }
}

fragment AnimalFragment on Animal {
  species
}`;

  const document: DocumentNode = parseOperationDocument(
    new Source(documentString, "Minify Query", { line: 1, column: 1 })
  );

  it("operation source strips insignificant whitespace within the definition.", () => {
    const compilationResult: CompilationResult = compileDocument(schema, document, false, false, true, emptyValidationOptions);
    const operation = compilationResult.operations[0];

    expect(operation.source).toEqual("query Test{allAnimals{__typename species}}");
  });

  it("fragment source strips insignificant whitespace within the definition.", () => {
    const compilationResult: CompilationResult = compileDocument(schema, document, false, false, true, emptyValidationOptions);
    const fragment = compilationResult.fragments[0];

    expect(fragment.source).toEqual("fragment AnimalFragment on Animal{__typename species}");
  });

  it("string literals inside a minified operation preserve internal whitespace.", () => {
    const searchDocString: string =
`query Search {
  search(text: "  hello  world  ")
}`;
    const searchDoc: DocumentNode = parseOperationDocument(
      new Source(searchDocString, "Minify Search", { line: 1, column: 1 })
    );

    const compilationResult: CompilationResult = compileDocument(schema, searchDoc, false, false, true, emptyValidationOptions);
    const operation = compilationResult.operations[0];

    expect(operation.source).toEqual('query Search{search(text:"  hello  world  ")}');
  });
});
