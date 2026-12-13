// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

enum ScreenshotWorkspaceCompletionTests {
    static func run(_ suite: TestSuite) {
        var results = [String]()
        let files = ScreenshotWorkspaceBatch { results.append($0) }
        files.record("success")
        suite.expect(results.isEmpty, "first pin cannot complete an open import")
        files.record("failed")
        files.record("success")
        files.close()
        suite.expect(results == ["failed"], "later pins cannot mask partial failure")

        results.removeAll()
        let scan = ScreenshotWorkspaceBatch { results.append($0) }
        let first = scan.submit()
        let second = scan.submit()
        scan.close()
        first("success")
        first("failed")
        suite.expect(results.isEmpty, "picker dismissal and duplicate callbacks cannot finish pending Vision work")
        second("success")
        scan.cancel()
        suite.expect(results == ["success"], "all scans succeed exactly once")

        results.removeAll()
        let stopped = ScreenshotWorkspaceBatch { results.append($0) }
        let late = stopped.submit()
        stopped.cancel()
        late("success")
        stopped.close()
        suite.expect(results == ["cancelled"], "late delivery cannot resurrect a cancelled import")

        for (items, expected) in [([], "cancelled"), (["success"], "success"),
                                  (["cancelled", "success"], "cancelled"), (["success", "denied"], "denied")] {
            results.removeAll()
            let batch = ScreenshotWorkspaceBatch { results.append($0) }
            items.forEach(batch.record)
            batch.close()
            suite.expect(results == [expected], "batch should finish as \(expected)")
        }
    }
}
