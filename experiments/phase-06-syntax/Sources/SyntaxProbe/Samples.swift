import Foundation

/// Generated source files of a given size: a template block repeated with
/// numbered names, so every copy parses as real code of the language.
enum Samples {
    static func make(_ language: String, bytes: Int) -> String {
        var text = header(language)
        var index = 0
        while text.utf8.count < bytes {
            text += block(language, index)
            index += 1
        }
        return text + footer(language)
    }

    private static func header(_ language: String) -> String {
        switch language {
        case "php": "<?php\n\nnamespace App\\Http\\Controllers;\n\nuse App\\Models\\Payment;\n\nfinal class BillingController extends Controller\n{\n"
        case "json": "{\n  \"items\": [\n"
        case "html": "<!doctype html>\n<html lang=\"en\">\n<head><meta charset=\"utf-8\"><title>Probe</title></head>\n<body>\n"
        default: ""
        }
    }

    private static func footer(_ language: String) -> String {
        switch language {
        case "php": "}\n"
        case "json": "    {\"id\": 0}\n  ]\n}\n"
        case "html": "</body>\n</html>\n"
        default: ""
        }
    }

    // swiftlint:disable line_length
    private static func block(_ language: String, _ i: Int) -> String {
        switch language {
        case "php":
            return """
                    /**
                     * Returns the payment history of the user, newest first.
                     * @param int $limit The page size.
                     */
                    #[Route('/billing/history\(i)', methods: ['GET'])]
                    public function history\(i)(Request $request, int $limit = 20): JsonResponse
                    {
                        // Only the user's own payments.
                        $payments = Payment::query()
                            ->where('user_id', $request->user()->id)
                            ->where("amount", '>', \(i) * 1.5)
                            ->latest()
                            ->paginate($limit);
                        if ($payments->isEmpty() && $this->strict) {
                            throw new \\RuntimeException("No payments for {$request->user()->name}\\n");
                        }
                        return response()->json(['data' => $payments, 'count' => \(i), 'ok' => true, 'next' => null]);
                    }


                """
        case "javascript", "typescript":
            let type = language == "typescript" ? ": Promise<Payment[]>" : ""
            let param = language == "typescript" ? "userId: number, limit = 20" : "userId, limit = 20"
            return """
                /**
                 * Loads the payment history of a user.
                 */
                export async function loadHistory\(i)(\(param))\(type) {
                  // Only the user's own payments.
                  const response = await fetch(`/billing/history/${userId}?limit=${limit}&page=\(i)`);
                  if (!response.ok) {
                    throw new Error("Request failed: " + response.status);
                  }
                  const data = await response.json();
                  return data.items.filter((item) => item.amount > \(i) * 1.5).map((item) => ({ ...item, seen: true }));
                }

                class Store\(i) extends Base {
                  #count = 0;
                  static default = null;
                  increment() { this.#count += 1; return this; }
                }


                """
        case "json":
            return """
                    {"id": \(i), "name": "Payment \(i)", "amount": \(Double(i) * 1.5), "paid": true, "note": null, "tags": ["a", "b\\n"], "user": {"id": \(i % 97), "email": "user\(i)@example.com"}},

                """
        case "yaml":
            return """
                job\(i):
                  # Runs the tests of one package.
                  runs-on: macos-15
                  timeout-minutes: \(i % 60 + 1)
                  env:
                    NAME: "package \(i)"
                    DEBUG: false
                  steps:
                    - uses: actions/checkout@v4
                    - name: Test
                      run: swift test --parallel
                      with:
                        retries: 3
                        token: &token\(i) secret-\(i)

                """
        case "markdown":
            return """
                ## Section \(i)

                Some *emphasis*, **strong text** and `inline code` with a [link](https://example.com/\(i)).

                - first item \(i)
                - second item with `code`

                ```php
                $value = \(i);
                ```

                > A quote of section \(i).


                """
        case "bash":
            return """
                # Builds package \(i) and reports the result.
                build_\(i)() {
                  local name="package-\(i)"
                  if [[ -f "$name/Package.swift" ]]; then
                    swift build --package-path "$name" 2>&1 | tee "logs/${name}.log"
                  else
                    echo "missing: $name" >&2; return 1
                  fi
                  for file in "$name"/*.swift; do echo "$file"; done
                  export RESULT_\(i)=$((\(i) * 2))
                }


                """
        case "swift":
            return """
                /// The state of payment \(i).
                @MainActor
                final class Payment\(i): Identifiable, Sendable {
                    let id = \(i)
                    private(set) var amount: Double = \(Double(i) * 1.5)
                    // A note set by the user.
                    var note: String? = "note \\(\(i))"

                    func apply(_ change: Double, reason: String = "manual") async throws -> Bool {
                        guard change > 0 else { throw PaymentError.invalid("\\(reason)") }
                        amount += change
                        return amount > 100 && note != nil
                    }
                }


                """
        case "css":
            return """
                /* Rows of list \(i). */
                .list-\(i) > .row:hover, #item-\(i)::after {
                  color: #3871e1;
                  margin: \(i % 20)px 4px 0 auto;
                  font: 13px/1.5 -apple-system, "SF Pro", sans-serif;
                  background: url("images/row-\(i).png") no-repeat;
                }
                @media (max-width: \(600 + i % 400)px) { .list-\(i) { display: none !important; } }


                """
        case "html":
            return """
                <section id="section-\(i)" class="card">
                  <!-- Section \(i) -->
                  <h2 title="Section &amp; \(i)">Section \(i)</h2>
                  <p>Some <strong>text</strong> and a <a href="https://example.com/\(i)" target="_blank">link</a>.</p>
                  <input type="checkbox" checked data-id="\(i)">
                </section>

                """
        default:
            return "line \(i)\n"
        }
    }
}
