import Foundation

/// A small PHP project in a temporary folder for the file tests and the
/// pictures of phase 06: sources in the highlighted languages, generated
/// folders, a link to a file and a link back to the project.
enum FileFixtures {
    static let controller = "app/Http/Controllers/BillingController.php"

    static let files: [String: String] = [
        controller: """
        <?php

        namespace App\\Http\\Controllers;

        use App\\Models\\Payment;
        use Illuminate\\Http\\JsonResponse;

        /**
         * The billing history of the signed-in user.
         */
        final class BillingController extends Controller
        {
            public const PAGE_SIZE = 20;

            // Newest payments first.
            public function history(Request $request): JsonResponse
            {
                $payments = Payment::query()
                    ->where('user_id', $request->user()->id)
                    ->latest()
                    ->paginate(self::PAGE_SIZE);

                return response()->json(['data' => $payments, 'ok' => true, "note" => "paid\\n"]);
            }
        }

        """,
        "routes/api.php": "<?php\n\nRoute::get('/billing/history', [BillingController::class, 'history']);\n",
        "resources/js/app.ts":
            "export function total(items: number[]): number {\n  return items.reduce((a, b) => a + b, 0);\n}\n",
        "resources/css/app.css": "/* Rows. */\n.billing > a:hover { color: #3871e1; margin: 4px; }\n",
        "resources/views/welcome.html": "<!doctype html>\n<p class=\"note\">Billing &amp; payments</p>\n",
        ".github/workflows/tests.yml":
            "# Runs the tests.\nname: tests\non: [push]\njobs:\n  test:\n    runs-on: macos-15\n",
        "composer.json": "{\n  \"name\": \"aidesk/billing\",\n  \"require\": {\"php\": \"^8.3\"}\n}\n",
        "README.md": "# Billing\n\nSee the [docs](https://example.com/docs).\n\n- run `composer test`\n",
        "deploy.sh": "#!/bin/zsh\n# Deploys the app.\nif [[ -n \"$1\" ]]; then\n  echo \"deploying $1\"\nfi\n",
        "Package.swift":
            "// swift-tools-version: 6.2\nimport PackageDescription\n\n@MainActor let name = \"Billing\"\n",
        "vendor/laravel/framework/src/Illuminate/Support/Str.php": "<?php\n\nclass Str {}\n",
        "vendor/autoload.php": "<?php\n",
        "node_modules/lodash/index.js": "module.exports = {};\n",
        "storage/logs/.gitkeep": "",
    ]

    /// Writes the project into a new temporary folder and returns it; the
    /// caller removes its parent.
    static func project(named name: String) throws -> URL {
        let parent = FileManager.default.temporaryDirectory.appending(
            path: "aidesk-files-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
        let root = parent.appending(path: name, directoryHint: .isDirectory)
        for (path, text) in files {
            let file = root.appending(path: path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file)
        }
        let manager = FileManager.default
        try manager.createSymbolicLink(
            atPath: root.appending(path: "readme-link.md").path, withDestinationPath: "README.md")
        try manager.createSymbolicLink(atPath: root.appending(path: "app/project").path, withDestinationPath: "..")
        return root
    }
}
