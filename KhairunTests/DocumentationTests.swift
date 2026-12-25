import XCTest
@testable import Khairun

final class DocumentationTests: XCTestCase {
    func testCatalogStructureAndUniqueIDs() {
        let sections = DocumentationCatalog.sections
        XCTAssertEqual(sections.count, 7)

        let allArticles = DocumentationCatalog.allArticles
        XCTAssertGreaterThanOrEqual(allArticles.count, 18)

        let uniqueSectionIDs = Set(sections.map(\.id))
        XCTAssertEqual(uniqueSectionIDs.count, sections.count, "Section IDs must be unique")

        let uniqueArticleIDs = Set(allArticles.map(\.id))
        XCTAssertEqual(uniqueArticleIDs.count, allArticles.count, "Article IDs must be unique")

        XCTAssertNotNil(DocumentationCatalog.article(withID: DocumentationCatalog.defaultArticleID))

        for section in sections {
            XCTAssertFalse(section.title.isEmpty)
            XCTAssertFalse(section.articles.isEmpty, "Section \(section.id) should contain articles")
            for article in section.articles {
                XCTAssertEqual(article.sectionID, section.id)
                XCTAssertFalse(article.title.isEmpty)
                XCTAssertFalse(article.summary.isEmpty)
                XCTAssertFalse(article.blocks.isEmpty)
            }
        }
    }

    func testUniqueHeadingAnchorsTablesAndValidTopicLinks() {
        for article in DocumentationCatalog.allArticles {
            let headingIDs = article.tableOfContents.map(\.id)
            XCTAssertEqual(
                Set(headingIDs).count,
                headingIDs.count,
                "Duplicate heading IDs in article \(article.id)"
            )

            for block in article.blocks {
                switch block {
                case .table(let headers, let rows):
                    XCTAssertFalse(headers.isEmpty, "Table headers cannot be empty in \(article.id)")
                    for row in rows {
                        XCTAssertEqual(
                            row.count,
                            headers.count,
                            "Table row column mismatch in article \(article.id)"
                        )
                    }
                case .topicLinks(_, let targetIDs):
                    XCTAssertFalse(targetIDs.isEmpty)
                    for targetID in targetIDs {
                        XCTAssertNotNil(
                            DocumentationCatalog.article(withID: targetID),
                            "Broken topic link '\(targetID)' in article '\(article.id)'"
                        )
                    }
                default:
                    break
                }
            }
        }
    }

    func testAdjacentArticleNavigation() {
        let all = DocumentationCatalog.allArticles
        guard let first = all.first, let last = all.last, all.count >= 3 else {
            XCTFail("Expected at least 3 documentation articles")
            return
        }

        let firstAdj = DocumentationCatalog.adjacentArticles(for: first.id)
        XCTAssertNil(firstAdj.previous)
        XCTAssertEqual(firstAdj.next?.id, all[1].id)

        let midAdj = DocumentationCatalog.adjacentArticles(for: all[1].id)
        XCTAssertEqual(midAdj.previous?.id, first.id)
        XCTAssertEqual(midAdj.next?.id, all[2].id)

        let lastAdj = DocumentationCatalog.adjacentArticles(for: last.id)
        XCTAssertEqual(lastAdj.previous?.id, all[all.count - 2].id)
        XCTAssertNil(lastAdj.next)
    }

    func testSearchEngineRankingAndSnippets() {
        XCTAssertTrue(DocSearchEngine.search(query: "   ", in: DocumentationCatalog.sections).isEmpty)

        let jsonHits = DocSearchEngine.search(query: "khairun.json", in: DocumentationCatalog.sections)
        XCTAssertEqual(jsonHits.first?.article.id, "khairun-json")
        XCTAssertFalse(jsonHits.first?.snippet.isEmpty ?? true)

        let dagHits = DocSearchEngine.search(query: "DAG", in: DocumentationCatalog.sections)
        XCTAssertTrue(dagHits.contains { $0.article.id == "dag-canvas" })

        let urlHits = DocSearchEngine.search(query: "khairun://", in: DocumentationCatalog.sections)
        XCTAssertEqual(urlHits.first?.article.id, "url-scheme-shortcuts")

        let nvmHits = DocSearchEngine.search(query: "nvm", in: DocumentationCatalog.sections)
        XCTAssertEqual(nvmHits.first?.article.id, "troubleshooting")

        let probeHits = DocSearchEngine.search(query: "readiness", in: DocumentationCatalog.sections)
        XCTAssertEqual(probeHits.first?.article.id, "readiness-probes")

        let shortcutHits = DocSearchEngine.search(query: "⌘F", in: DocumentationCatalog.sections)
        XCTAssertFalse(shortcutHits.isEmpty)
    }

    func testNavigationHistoryStack() {
        var history = DocNavigationHistory(initialArticleID: "overview")
        XCTAssertFalse(history.canGoBack)
        XCTAssertFalse(history.canGoForward)

        // Navigating to the current article is a no-op
        history.navigate(to: "overview")
        XCTAssertFalse(history.canGoBack)

        history.navigate(to: "quick-start")
        history.navigate(to: "dag-canvas")
        XCTAssertEqual(history.currentArticleID, "dag-canvas")
        XCTAssertTrue(history.canGoBack)
        XCTAssertFalse(history.canGoForward)

        XCTAssertEqual(history.goBack(), "quick-start")
        XCTAssertEqual(history.currentArticleID, "quick-start")
        XCTAssertTrue(history.canGoBack)
        XCTAssertTrue(history.canGoForward)

        XCTAssertEqual(history.goForward(), "dag-canvas")
        XCTAssertEqual(history.currentArticleID, "dag-canvas")
        XCTAssertFalse(history.canGoForward)

        // Going back and branching clears forwardStack
        _ = history.goBack()
        history.navigate(to: "khairun-json")
        XCTAssertEqual(history.currentArticleID, "khairun-json")
        XCTAssertFalse(history.canGoForward)
        XCTAssertEqual(history.goBack(), "quick-start")
    }
}
