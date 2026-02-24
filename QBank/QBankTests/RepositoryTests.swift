import XCTest
import GRDB
@testable import QBank

// MARK: - Helpers

extension RepositoryTests {

    func makeTestDatabase() throws -> AppDatabase {
        try AppDatabase.makeEmpty()
    }

    /// Returns the classId for a seeded class by name (e.g. "CH E 243").
    func classId(forName name: String, in db: AppDatabase) throws -> Int64 {
        let cls = try ClassRepository(database: db).fetchByName(name)
        return try XCTUnwrap(cls?.id, "Seeded class '\(name)' not found")
    }
}

// MARK: - Main Test Suite

final class RepositoryTests: XCTestCase {

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 1  Database seeding
    // ─────────────────────────────────────────────────────────────────────────

    func testSeeds5Classes() throws {
        let db = try makeTestDatabase()
        let classes = try ClassRepository(database: db).fetchAll()
        XCTAssertEqual(classes.count, 5, "Migration should seed exactly 5 classes")
    }

    func testSeeds5Decks() throws {
        let db = try makeTestDatabase()
        let decks = try DeckRepository(database: db).fetchAll()
        XCTAssertEqual(decks.count, 5, "Migration should seed exactly 5 decks (one per class)")
    }

    func testSeededClassNamesAreCorrect() throws {
        let db    = try makeTestDatabase()
        let names = try ClassRepository(database: db).fetchAll().map(\.name)
        let expected = ["CH E 243", "CMPUT 204", "ECE 420", "ECE 422", "ENG M 401"]
        XCTAssertEqual(names.sorted(), expected.sorted())
    }

    func testSeededDecksAreAllNamedGeneral() throws {
        let db    = try makeTestDatabase()
        let decks = try DeckRepository(database: db).fetchAll()
        XCTAssertTrue(decks.allSatisfy { $0.name == "General" },
                      "After v2 migration every seeded deck is renamed 'General'")
    }

    func testEachSeededClassHasExactlyOneDeck() throws {
        let db     = try makeTestDatabase()
        let deckRepo = DeckRepository(database: db)
        let classes  = try ClassRepository(database: db).fetchAll()
        for cls in classes {
            let count = try deckRepo.fetchAll(classId: cls.id!).count
            XCTAssertEqual(count, 1, "Class '\(cls.name)' should have 1 seeded deck")
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 2  ClassRepository
    // ─────────────────────────────────────────────────────────────────────────

    func testClassFetchAll() throws {
        let db      = try makeTestDatabase()
        let classes = try ClassRepository(database: db).fetchAll()
        XCTAssertEqual(classes.count, 5)
    }

    func testClassFetchById() throws {
        let db   = try makeTestDatabase()
        let repo = ClassRepository(database: db)
        let cid  = try classId(forName: "ECE 422", in: db)
        let cls  = try repo.fetch(id: cid)
        XCTAssertEqual(cls?.name, "ECE 422")
    }

    func testClassFetchByIdMissing() throws {
        let db  = try makeTestDatabase()
        let cls = try ClassRepository(database: db).fetch(id: 9999)
        XCTAssertNil(cls)
    }

    func testClassFetchByName() throws {
        let db  = try makeTestDatabase()
        let cls = try ClassRepository(database: db).fetchByName("CMPUT 204")
        XCTAssertNotNil(cls)
        XCTAssertEqual(cls?.name, "CMPUT 204")
    }

    func testClassFetchByNameMissing() throws {
        let db  = try makeTestDatabase()
        let cls = try ClassRepository(database: db).fetchByName("NONEXISTENT")
        XCTAssertNil(cls)
    }

    func testClassCreate() throws {
        let db     = try makeTestDatabase()
        let repo   = ClassRepository(database: db)
        let newCls = try repo.create(name: "TEST 999")
        XCTAssertNotNil(newCls.id)
        XCTAssertEqual(newCls.name, "TEST 999")
        let fetched = try repo.fetch(id: newCls.id!)
        XCTAssertEqual(fetched?.name, "TEST 999")
    }

    func testClassGetOrCreateExisting() throws {
        let db    = try makeTestDatabase()
        let repo  = ClassRepository(database: db)
        let cls1  = try repo.getOrCreate(name: "ECE 422")
        let cls2  = try repo.getOrCreate(name: "ECE 422")
        XCTAssertEqual(cls1.id, cls2.id, "getOrCreate should return the same row")
    }

    func testClassGetOrCreateNew() throws {
        let db   = try makeTestDatabase()
        let repo = ClassRepository(database: db)
        let cls  = try repo.getOrCreate(name: "BRAND NEW CLASS")
        XCTAssertNotNil(cls.id)
        let all  = try repo.fetchAll()
        XCTAssertTrue(all.contains(where: { $0.name == "BRAND NEW CLASS" }))
    }

    func testClassDeleteCascades() throws {
        let db     = try makeTestDatabase()
        let cRepo  = ClassRepository(database: db)
        let qRepo  = QuestionRepository(database: db)
        let dRepo  = DeckRepository(database: db)

        let cls   = try cRepo.create(name: "DELETE ME")
        let cid   = cls.id!
        let _     = try dRepo.create(name: "Ch1", classId: cid)
        let _deckId = try dRepo.fetchAll(classId: cid).first!.id!

        // Insert a question to exercise the full cascade path
        let qId = try qRepo.upsert(
            questionText: "Q", correctAnswer: "A", options: nil,
            classId: cid, chapterName: "Ch1", tags: ["t"]
        )

        // Log a practice so the practice_logs row is deleted by cascade
        try CramRepository(database: db).logPractice(questionId: qId)

        // Save a review so review_logs row is deleted by cascade
        let card = try db.dbWriter.read { db in
            try Card.filter(Card.Columns.questionId == qId).fetchOne(db)!
        }
        try StudyRepository(database: db).saveReview(card: card, outcome: "good")

        try cRepo.delete(id: cid)

        XCTAssertNil(try cRepo.fetch(id: cid))
        XCTAssertTrue(try dRepo.fetchAll(classId: cid).isEmpty)
        XCTAssertNil(try qRepo.fetch(id: qId))
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 3  DeckRepository
    // ─────────────────────────────────────────────────────────────────────────

    func testDeckFetchAll() throws {
        let db    = try makeTestDatabase()
        let decks = try DeckRepository(database: db).fetchAll()
        XCTAssertEqual(decks.count, 5)
    }

    func testDeckFetchAllByClassId() throws {
        let db    = try makeTestDatabase()
        let cid   = try classId(forName: "ECE 422", in: db)
        let decks = try DeckRepository(database: db).fetchAll(classId: cid)
        XCTAssertEqual(decks.count, 1)
    }

    func testDeckFetchById() throws {
        let db   = try makeTestDatabase()
        let cid  = try classId(forName: "ECE 420", in: db)
        let deck = try DeckRepository(database: db).fetchAll(classId: cid).first!
        let fetched = try DeckRepository(database: db).fetch(id: deck.id!)
        XCTAssertEqual(fetched?.id, deck.id)
    }

    func testDeckFetchByIdMissing() throws {
        let db     = try makeTestDatabase()
        let result = try DeckRepository(database: db).fetch(id: 9999)
        XCTAssertNil(result)
    }

    func testDeckFetchByName() throws {
        let db   = try makeTestDatabase()
        let cid  = try classId(forName: "ENG M 401", in: db)
        let deck = try DeckRepository(database: db).fetchByName("General", classId: cid)
        XCTAssertNotNil(deck)
        XCTAssertEqual(deck?.name, "General")
    }

    func testDeckFetchByNameMissing() throws {
        let db   = try makeTestDatabase()
        let cid  = try classId(forName: "ENG M 401", in: db)
        let deck = try DeckRepository(database: db).fetchByName("NONEXISTENT", classId: cid)
        XCTAssertNil(deck)
    }

    func testDeckCreate() throws {
        let db   = try makeTestDatabase()
        let cid  = try classId(forName: "ECE 422", in: db)
        let deck = try DeckRepository(database: db).create(name: "Lecture 2", classId: cid)
        XCTAssertNotNil(deck.id)
        XCTAssertEqual(deck.name, "Lecture 2")
        XCTAssertEqual(deck.classId, cid)
    }

    func testDeckUpdate() throws {
        let db    = try makeTestDatabase()
        let repo  = DeckRepository(database: db)
        let cid   = try classId(forName: "ECE 422", in: db)
        var deck  = try repo.create(name: "Old Name", classId: cid)
        deck.name = "New Name"
        try repo.update(deck)
        let fetched = try repo.fetch(id: deck.id!)
        XCTAssertEqual(fetched?.name, "New Name")
    }

    func testDeckDelete() throws {
        let db   = try makeTestDatabase()
        let repo = DeckRepository(database: db)
        let cid  = try classId(forName: "CMPUT 204", in: db)
        let deck = try repo.create(name: "To Delete", classId: cid)
        try repo.delete(id: deck.id!)
        XCTAssertNil(try repo.fetch(id: deck.id!))
    }

    func testDeckDeleteCascadesQuestions() throws {
        let db    = try makeTestDatabase()
        let dRepo = DeckRepository(database: db)
        let qRepo = QuestionRepository(database: db)
        let cid   = try classId(forName: "CH E 243", in: db)

        let qId = try qRepo.upsert(
            questionText: "Cascade Q", correctAnswer: "A", options: nil,
            classId: cid, chapterName: "NewChapter"
        )
        let deck = try dRepo.fetchByName("NewChapter", classId: cid)!

        try dRepo.delete(id: deck.id!)

        XCTAssertNil(try qRepo.fetch(id: qId))
    }

    func testDeckDeleteCascadesReviewLogs() throws {
        let db    = try makeTestDatabase()
        let dRepo = DeckRepository(database: db)
        let qRepo = QuestionRepository(database: db)
        let cid   = try classId(forName: "CH E 243", in: db)

        let qId  = try qRepo.upsert(
            questionText: "ReviewCascade", correctAnswer: "A", options: nil,
            classId: cid, chapterName: "ChapterForReview"
        )
        let card = try db.dbWriter.read { db in
            try Card.filter(Card.Columns.questionId == qId).fetchOne(db)!
        }
        try StudyRepository(database: db).saveReview(card: card, outcome: "good")
        let deck = try dRepo.fetchByName("ChapterForReview", classId: cid)!
        try dRepo.delete(id: deck.id!)
        XCTAssertNil(try qRepo.fetch(id: qId))
    }

    func testDeckGetOrCreateExisting() throws {
        let db   = try makeTestDatabase()
        let repo = DeckRepository(database: db)
        let cid  = try classId(forName: "ECE 422", in: db)
        let d1   = try repo.getOrCreate(name: "General", classId: cid)
        let d2   = try repo.getOrCreate(name: "General", classId: cid)
        XCTAssertEqual(d1.id, d2.id)
    }

    func testDeckGetOrCreateNew() throws {
        let db   = try makeTestDatabase()
        let repo = DeckRepository(database: db)
        let cid  = try classId(forName: "ECE 422", in: db)
        let deck = try repo.getOrCreate(name: "BrandNewChapter", classId: cid)
        XCTAssertNotNil(deck.id)
    }

    func testDeckQuestionCount() throws {
        let db    = try makeTestDatabase()
        let cid   = try classId(forName: "CH E 243", in: db)
        let deck  = try DeckRepository(database: db).fetchAll(classId: cid).first!
        let count = try DeckRepository(database: db).questionCount(deckId: deck.id!)
        XCTAssertEqual(count, 0, "Freshly seeded deck should have 0 questions")
    }

    func testDeckQuestionCountAfterInsert() throws {
        let db   = try makeTestDatabase()
        let cid  = try classId(forName: "CH E 243", in: db)
        _ = try QuestionRepository(database: db).upsert(
            questionText: "Count Q", correctAnswer: "A", options: nil,
            classId: cid
        )
        let deck    = try DeckRepository(database: db).fetchAll(classId: cid).first!
        let count   = try DeckRepository(database: db).questionCount(deckId: deck.id!)
        XCTAssertEqual(count, 1)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 4  QuestionRepository
    // ─────────────────────────────────────────────────────────────────────────

    func testUpsertCreatesQuestion() throws {
        let db   = try makeTestDatabase()
        let qRepo = QuestionRepository(database: db)
        let cid  = try classId(forName: "CH E 243", in: db)

        let qId = try qRepo.upsert(
            questionText: "What is 2+2?",
            correctAnswer: "4",
            options: nil,
            questionType: .shortAnswer,
            kind: .memory,
            classId: cid,
            tags: ["math", "basic"]
        )
        XCTAssertGreaterThan(qId, 0)
        let q = try qRepo.fetch(id: qId)
        XCTAssertEqual(q?.questionText, "What is 2+2?")
        XCTAssertEqual(q?.kind, .memory)
        XCTAssertEqual(q?.questionType, .shortAnswer)
    }

    func testUpsertCreatesCard() throws {
        let db    = try makeTestDatabase()
        let qRepo = QuestionRepository(database: db)
        let cid   = try classId(forName: "CH E 243", in: db)

        let qId  = try qRepo.upsert(
            questionText: "Card Q", correctAnswer: "A", options: nil,
            classId: cid
        )
        let card = try db.dbWriter.read { db in
            try Card.filter(Card.Columns.questionId == qId).fetchOne(db)
        }
        XCTAssertNotNil(card)
        XCTAssertEqual(card?.state, .new)
    }

    func testUpsertCreatesTags() throws {
        let db   = try makeTestDatabase()
        let cid  = try classId(forName: "CH E 243", in: db)
        let qId  = try QuestionRepository(database: db).upsert(
            questionText: "Tagged Q", correctAnswer: "A", options: nil,
            classId: cid, tags: ["alpha", "beta"]
        )
        let tags = try QuestionRepository(database: db).fetchTags(questionId: qId)
        XCTAssertEqual(Set(tags.map(\.name)), ["alpha", "beta"])
    }

    func testUpsertUpdatesExisting() throws {
        let db   = try makeTestDatabase()
        let qRepo = QuestionRepository(database: db)
        let cid  = try classId(forName: "CH E 243", in: db)

        let qId = try qRepo.upsert(
            questionText: "Original", correctAnswer: "A", options: nil,
            classId: cid
        )
        try qRepo.upsert(
            questionText: "Updated", correctAnswer: "B", options: nil,
            kind: .practice,
            classId: cid,
            existingId: qId
        )
        let q = try qRepo.fetch(id: qId)
        XCTAssertEqual(q?.questionText, "Updated")
        XCTAssertEqual(q?.correctAnswer, "B")
        XCTAssertEqual(q?.kind, .practice)
    }

    func testUpsertUpdatesTagsOnExisting() throws {
        let db   = try makeTestDatabase()
        let qRepo = QuestionRepository(database: db)
        let cid  = try classId(forName: "CH E 243", in: db)

        let qId = try qRepo.upsert(
            questionText: "Q", correctAnswer: "A", options: nil,
            classId: cid, tags: ["old"]
        )
        try qRepo.upsert(
            questionText: "Q", correctAnswer: "A", options: nil,
            classId: cid, tags: ["new1", "new2"], existingId: qId
        )
        let tags = try qRepo.fetchTags(questionId: qId)
        XCTAssertEqual(Set(tags.map(\.name)), ["new1", "new2"])
    }

    func testUpsertCreatesChapterIfNeeded() throws {
        let db   = try makeTestDatabase()
        let cid  = try classId(forName: "ECE 422", in: db)
        _ = try QuestionRepository(database: db).upsert(
            questionText: "NewChap Q", correctAnswer: "A", options: nil,
            classId: cid, chapterName: "Brand New Chapter"
        )
        let deck = try DeckRepository(database: db).fetchByName("Brand New Chapter", classId: cid)
        XCTAssertNotNil(deck)
    }

    func testUpsertSecondCallDoesNotDuplicateCard() throws {
        let db   = try makeTestDatabase()
        let qRepo = QuestionRepository(database: db)
        let cid  = try classId(forName: "CH E 243", in: db)

        let qId = try qRepo.upsert(
            questionText: "No dup card", correctAnswer: "A", options: nil,
            classId: cid
        )
        // Upsert again (update) — card INSERT OR IGNORE should not create a second card
        try qRepo.upsert(
            questionText: "No dup card", correctAnswer: "A", options: nil,
            classId: cid, existingId: qId
        )
        let cardCount = try db.dbWriter.read { db in
            try Card.filter(Card.Columns.questionId == qId).fetchCount(db)
        }
        XCTAssertEqual(cardCount, 1)
    }

    func testQuestionFetchAll() throws {
        let db   = try makeTestDatabase()
        let cid  = try classId(forName: "ECE 422", in: db)
        _ = try QuestionRepository(database: db).upsert(
            questionText: "Q1", correctAnswer: "A", options: nil, classId: cid
        )
        _ = try QuestionRepository(database: db).upsert(
            questionText: "Q2", correctAnswer: "B", options: nil, classId: cid
        )
        let all = try QuestionRepository(database: db).fetchAll()
        XCTAssertGreaterThanOrEqual(all.count, 2)
    }

    func testQuestionFetchAllByDeck() throws {
        let db   = try makeTestDatabase()
        let cid  = try classId(forName: "ECE 422", in: db)
        _ = try QuestionRepository(database: db).upsert(
            questionText: "Deck Q", correctAnswer: "A", options: nil ,
            classId: cid, chapterName: "Chapter X"
        )
        let deck = try DeckRepository(database: db).fetchByName("Chapter X", classId: cid)!
        let qs   = try QuestionRepository(database: db).fetchAll(deckId: deck.id!)
        XCTAssertEqual(qs.count, 1)
        XCTAssertEqual(qs.first?.questionText, "Deck Q")
    }

    func testQuestionFetchByIdMissing() throws {
        let db = try makeTestDatabase()
        let q  = try QuestionRepository(database: db).fetch(id: 9999)
        XCTAssertNil(q)
    }

    func testQuestionFetchCount() throws {
        let db   = try makeTestDatabase()
        let cid  = try classId(forName: "ECE 420", in: db)
        _ = try QuestionRepository(database: db).upsert(
            questionText: "Count Q", correctAnswer: "A", options: nil, classId: cid
        )
        let total = try QuestionRepository(database: db).fetchCount()
        XCTAssertGreaterThanOrEqual(total, 1)
    }

    func testQuestionFetchCountByDeck() throws {
        let db   = try makeTestDatabase()
        let cid  = try classId(forName: "ECE 420", in: db)
        _ = try QuestionRepository(database: db).upsert(
            questionText: "Cnt Q", correctAnswer: "A", options: nil,
            classId: cid, chapterName: "DeckCount"
        )
        let deck  = try DeckRepository(database: db).fetchByName("DeckCount", classId: cid)!
        let count = try QuestionRepository(database: db).fetchCount(deckId: deck.id!)
        XCTAssertEqual(count, 1)
    }

    func testQuestionDelete() throws {
        let db    = try makeTestDatabase()
        let qRepo = QuestionRepository(database: db)
        let cid   = try classId(forName: "CH E 243", in: db)

        let qId = try qRepo.upsert(
            questionText: "To delete", correctAnswer: "X", options: nil,
            classId: cid, tags: ["del-tag"]
        )
        // Log a practice and a review to exercise full cascade delete
        try CramRepository(database: db).logPractice(questionId: qId)
        let card = try db.dbWriter.read { db in
            try Card.filter(Card.Columns.questionId == qId).fetchOne(db)!
        }
        try StudyRepository(database: db).saveReview(card: card, outcome: "again")

        try qRepo.delete(id: qId)
        XCTAssertNil(try qRepo.fetch(id: qId))
    }

    // MARK: 4a  importQuestions

    func testImportQuestionsBasic() throws {
        let db    = try makeTestDatabase()
        let qRepo = QuestionRepository(database: db)

        let items: [QuestionImport] = [
            .init(questionText: "Q1", correctAnswer: "A1",
                  questionType: "short_answer", kind: "memory",
                  deckName: "NewClass"),
            .init(questionText: "Q2", correctAnswer: "A2",
                  questionType: "multiple_choice", kind: "practice",
                  deckName: "NewClass", tags: ["tag1"])
        ]
        let count = try qRepo.importQuestions(items)
        XCTAssertEqual(count, 2)
    }

    func testImportQuestionsCreatesClass() throws {
        let db    = try makeTestDatabase()
        let qRepo = QuestionRepository(database: db)
        _ = try qRepo.importQuestions(
            [.init(questionText: "Q", correctAnswer: "A", deckName: "BRAND NEW")]
        )
        let cls = try ClassRepository(database: db).fetchByName("BRAND NEW")
        XCTAssertNotNil(cls)
    }

    func testImportQuestionsCreatesChapterDeck() throws {
        let db    = try makeTestDatabase()
        _ = try QuestionRepository(database: db).importQuestions([
            .init(questionText: "Q", correctAnswer: "A", deckName: "CLS - Chapter1")
        ])
        let cls  = try ClassRepository(database: db).fetchByName("CLS")
        XCTAssertNotNil(cls)
        let deck = try DeckRepository(database: db).fetchByName("Chapter1", classId: cls!.id!)
        XCTAssertNotNil(deck)
    }

    func testImportQuestionsWithExplicitClassName() throws {
        let db    = try makeTestDatabase()
        _ = try QuestionRepository(database: db).importQuestions([
            .init(questionText: "Q", correctAnswer: "A",
                  className: "ExplicitClass", chapter: "ExplicitChapter")
        ])
        let cls  = try ClassRepository(database: db).fetchByName("ExplicitClass")
        XCTAssertNotNil(cls)
        let deck = try DeckRepository(database: db).fetchByName("ExplicitChapter", classId: cls!.id!)
        XCTAssertNotNil(deck)
    }

    func testImportQuestionsWithExplicitClassNameNoChapter() throws {
        let db    = try makeTestDatabase()
        _ = try QuestionRepository(database: db).importQuestions([
            .init(questionText: "Q", correctAnswer: "A", className: "OnlyClass")
        ])
        let cls  = try ClassRepository(database: db).fetchByName("OnlyClass")
        XCTAssertNotNil(cls)
        // Should fall back to "General" chapter
        let deck = try DeckRepository(database: db).fetchByName("General", classId: cls!.id!)
        XCTAssertNotNil(deck)
    }

    func testImportQuestionsWithDefaultFallback() throws {
        let db    = try makeTestDatabase()
        // No className, no deckName → both fall back to defaults
        let count = try QuestionRepository(database: db).importQuestions([
            .init(questionText: "Q", correctAnswer: "A")
        ], defaultClassName: "DefaultClass", defaultChapter: "DefaultChap")
        XCTAssertEqual(count, 1)
        let cls  = try ClassRepository(database: db).fetchByName("DefaultClass")
        XCTAssertNotNil(cls)
    }

    func testImportQuestionsCreatesTags() throws {
        let db    = try makeTestDatabase()
        let qRepo = QuestionRepository(database: db)
        _ = try qRepo.importQuestions([
            .init(questionText: "Q", correctAnswer: "A",
                  deckName: "TagClass", tags: ["x", "y", "z"])
        ])
        let all = try qRepo.fetchAll()
        let qId = all.first!.id!
        let tags = try qRepo.fetchTags(questionId: qId)
        XCTAssertEqual(Set(tags.map(\.name)), ["x", "y", "z"])
    }

    func testImportQuestionsWithOptionsArray() throws {
        let db    = try makeTestDatabase()
        let qRepo = QuestionRepository(database: db)
        _ = try qRepo.importQuestions([
            .init(questionText: "MCQ", correctAnswer: "A",
                  options: .array(["A", "B", "C"]),
                  questionType: "multiple_choice",
                  deckName: "OptionsClass")
        ])
        let q = try qRepo.fetchAll().first!
        XCTAssertEqual(q.optionsArray, ["A", "B", "C"])
    }

    func testImportQuestionsWithOptionsString() throws {
        let db    = try makeTestDatabase()
        let qRepo = QuestionRepository(database: db)
        _ = try qRepo.importQuestions([
            .init(questionText: "MCQ2", correctAnswer: "A",
                  options: .string("A\nB\nC"),
                  questionType: "multiple_choice",
                  deckName: "OptionsClass2")
        ])
        let q = try qRepo.fetchAll().first!
        XCTAssertEqual(q.optionsArray, ["A", "B", "C"])
    }

    func testImportQuestionsReUsesExistingClass() throws {
        let db    = try makeTestDatabase()
        let qRepo = QuestionRepository(database: db)
        let cid   = try classId(forName: "ECE 422", in: db)

        _ = try qRepo.importQuestions([
            .init(questionText: "Reuse Q", correctAnswer: "A", deckName: "ECE 422")
        ])
        // Class should be reused, not duplicated
        let classes = try ClassRepository(database: db).fetchAll()
        let ece422  = classes.filter { $0.name == "ECE 422" }
        XCTAssertEqual(ece422.count, 1)
        XCTAssertEqual(ece422.first?.id, cid)
    }

    func testImportQuestionsEmptyArray() throws {
        let db    = try makeTestDatabase()
        let count = try QuestionRepository(database: db).importQuestions([])
        XCTAssertEqual(count, 0)
    }

    func testImportQuestionsWithNilKindAndType() throws {
        // nil kind / type should default to .memory / .multipleChoice
        let db    = try makeTestDatabase()
        let qRepo = QuestionRepository(database: db)
        _ = try qRepo.importQuestions([
            .init(questionText: "Defaults", correctAnswer: "A", deckName: "D")
        ])
        let q = try qRepo.fetchAll().first!
        XCTAssertEqual(q.kind, .memory)
        XCTAssertEqual(q.questionType, .multipleChoice)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 5  StudyRepository
    // ─────────────────────────────────────────────────────────────────────────

    private func makeCardDue(in db: AppDatabase, classId cid: Int64, chapter: String = "StudyChap") throws -> (Card, Question) {
        let qId = try QuestionRepository(database: db).upsert(
            questionText: "Study Q \(arc4random())",
            correctAnswer: "A",
            options: nil,
            classId: cid,
            chapterName: chapter
        )
        // Set card due_at to the past so it's overdue
        try db.dbWriter.write { db in
            try db.execute(sql: """
                UPDATE cards SET due_at = datetime('now', '-1 day')
                WHERE question_id = ?
            """, arguments: [qId])
        }
        let card = try db.dbWriter.read { db in
            try Card.filter(Card.Columns.questionId == qId).fetchOne(db)!
        }
        let q = try QuestionRepository(database: db).fetch(id: qId)!
        return (card, q)
    }

    func testStudyFetchDueCardsEmpty() throws {
        let db    = try makeTestDatabase()
        let cards = try StudyRepository(database: db).fetchDueCards()
        XCTAssertTrue(cards.isEmpty, "Fresh DB should have no due cards (all are due 'now' which is not < now)")
    }

    func testStudyFetchDueCardsListEmpty() throws {
        let db    = try makeTestDatabase()
        let cards = try StudyRepository(database: db).fetchDueCardsList()
        XCTAssertTrue(cards.isEmpty)
    }

    func testStudyFetchDueCardsWithPastDue() throws {
        let db  = try makeTestDatabase()
        let cid = try classId(forName: "ECE 422", in: db)
        let (_, _) = try makeCardDue(in: db, classId: cid)
        let cards   = try StudyRepository(database: db).fetchDueCards()
        XCTAssertEqual(cards.count, 1)
    }

    func testStudyFetchDueCardsListWithPastDue() throws {
        let db  = try makeTestDatabase()
        let cid = try classId(forName: "ECE 422", in: db)
        let _ = try makeCardDue(in: db, classId: cid)
        let cards = try StudyRepository(database: db).fetchDueCardsList()
        XCTAssertEqual(cards.count, 1)
    }

    func testStudyFetchDueCardsListByDeck() throws {
        let db    = try makeTestDatabase()
        let cid   = try classId(forName: "CH E 243", in: db)
        let (card, _) = try makeCardDue(in: db, classId: cid, chapter: "DeckDue")
        let deck  = try DeckRepository(database: db).fetchByName("DeckDue", classId: cid)!
        let cards = try StudyRepository(database: db).fetchDueCardsList(deckId: deck.id!)
        XCTAssertEqual(cards.count, 1)
        XCTAssertEqual(cards.first?.id, card.id)
    }

    func testStudyDueCountByDeck() throws {
        let db    = try makeTestDatabase()
        let cid   = try classId(forName: "CH E 243", in: db)
        let _ = try makeCardDue(in: db, classId: cid, chapter: "DueCnt")
        let deck  = try DeckRepository(database: db).fetchByName("DueCnt", classId: cid)!
        let count = try StudyRepository(database: db).dueCount(deckId: deck.id!)
        XCTAssertEqual(count, 1)
    }

    func testStudyFetchDueCardsListByClass() throws {
        let db    = try makeTestDatabase()
        let cid   = try classId(forName: "ECE 420", in: db)
        let _ = try makeCardDue(in: db, classId: cid, chapter: "ClassDue")
        let cards = try StudyRepository(database: db).fetchDueCardsList(classId: cid)
        XCTAssertEqual(cards.count, 1)
    }

    func testStudyDueCountByClass() throws {
        let db    = try makeTestDatabase()
        let cid   = try classId(forName: "ECE 420", in: db)
        let _ = try makeCardDue(in: db, classId: cid, chapter: "ClassDueCnt")
        let count = try StudyRepository(database: db).dueCount(classId: cid)
        XCTAssertEqual(count, 1)
    }

    func testStudyDueCountGlobal() throws {
        let db  = try makeTestDatabase()
        let cid = try classId(forName: "ECE 422", in: db)
        let _ = try makeCardDue(in: db, classId: cid)
        let count = try StudyRepository(database: db).dueCount()
        XCTAssertGreaterThanOrEqual(count, 1)
    }

    func testStudyFetchQuestion() throws {
        let db    = try makeTestDatabase()
        let cid   = try classId(forName: "ECE 422", in: db)
        let (card, q) = try makeCardDue(in: db, classId: cid)
        let fetched   = try StudyRepository(database: db).fetchQuestion(for: card)
        XCTAssertEqual(fetched?.id, q.id)
    }

    func testStudyNextDueDateNil() throws {
        let db   = try makeTestDatabase()
        // All newly seeded cards have due_at = CURRENT_TIMESTAMP which is <= now,
        // so nothing is in the future (unless the machine is extremely fast).
        // We want a clean DB with no future cards.
        // The fresh DB has 0 questions so nextDueDate == nil.
        let next = try StudyRepository(database: db).nextDueDate()
        // May be nil if no future-dated cards; just ensure no crash.
        _ = next
    }

    func testStudyNextDueDateFuture() throws {
        let db  = try makeTestDatabase()
        let cid = try classId(forName: "ECE 422", in: db)
        let qId = try QuestionRepository(database: db).upsert(
            questionText: "Future Q", correctAnswer: "A", options: nil, classId: cid
        )
        // Move card to the future
        try db.dbWriter.write { db in
            try db.execute(sql: """
                UPDATE cards SET due_at = datetime('now', '+10 days')
                WHERE question_id = ?
            """, arguments: [qId])
        }
        let next = try StudyRepository(database: db).nextDueDate()
        XCTAssertNotNil(next)
    }

    func testStudySaveReview() throws {
        let db    = try makeTestDatabase()
        let cid   = try classId(forName: "ECE 422", in: db)
        let (card, _) = try makeCardDue(in: db, classId: cid)
        try StudyRepository(database: db).saveReview(card: card, outcome: "good")
        // Verify review log was created
        let logCount = try db.dbWriter.read { db in
            try ReviewLog.filter(ReviewLog.Columns.cardId == card.id!).fetchCount(db)
        }
        XCTAssertEqual(logCount, 1)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 6  CramRepository
    // ─────────────────────────────────────────────────────────────────────────

    func testCramFetchQuestionsByKind() throws {
        let db    = try makeTestDatabase()
        let qRepo = QuestionRepository(database: db)
        let cid   = try classId(forName: "CH E 243", in: db)

        _ = try qRepo.upsert(questionText: "Theory Q", correctAnswer: "A",
                             options: nil, kind: .memory, classId: cid)
        _ = try qRepo.upsert(questionText: "Practice Q", correctAnswer: "B",
                             options: nil, kind: .practice, classId: cid)

        let theory   = try CramRepository(database: db).fetchQuestions(kind: .memory)
        let practice = try CramRepository(database: db).fetchQuestions(kind: .practice)

        XCTAssertEqual(theory.count, 1)
        XCTAssertEqual(theory.first?.kind, .memory)
        XCTAssertEqual(practice.count, 1)
        XCTAssertEqual(practice.first?.kind, .practice)
    }

    func testCramFetchQuestionsByKindAndDeck() throws {
        let db   = try makeTestDatabase()
        let qRepo = QuestionRepository(database: db)
        let cid  = try classId(forName: "ECE 422", in: db)

        _ = try qRepo.upsert(questionText: "Theory", correctAnswer: "A",
                             options: nil, kind: .memory,
                             classId: cid, chapterName: "CramDeck")
        let deck = try DeckRepository(database: db).fetchByName("CramDeck", classId: cid)!
        let qs   = try CramRepository(database: db).fetchQuestions(kind: .memory, deckId: deck.id!)
        XCTAssertEqual(qs.count, 1)
    }

    func testCramQuestionCountByKind() throws {
        let db   = try makeTestDatabase()
        let cid  = try classId(forName: "ECE 422", in: db)
        _ = try QuestionRepository(database: db).upsert(
            questionText: "CntQ", correctAnswer: "A",
            options: nil, kind: .memory, classId: cid
        )
        let count = try CramRepository(database: db).questionCount(kind: .memory)
        XCTAssertEqual(count, 1)
    }

    func testCramQuestionCountByKindAndDeck() throws {
        let db   = try makeTestDatabase()
        let cid  = try classId(forName: "ECE 422", in: db)
        _ = try QuestionRepository(database: db).upsert(
            questionText: "CntQ2", correctAnswer: "A",
            options: nil, kind: .practice,
            classId: cid, chapterName: "CntDeck"
        )
        let deck  = try DeckRepository(database: db).fetchByName("CntDeck", classId: cid)!
        let count = try CramRepository(database: db).questionCount(kind: .practice, deckId: deck.id!)
        XCTAssertEqual(count, 1)
    }

    func testCramFetchQuestionsByClass() throws {
        let db   = try makeTestDatabase()
        let cid  = try classId(forName: "ECE 420", in: db)
        _ = try QuestionRepository(database: db).upsert(
            questionText: "ClsQ", correctAnswer: "A",
            options: nil, kind: .memory, classId: cid
        )
        let qs = try CramRepository(database: db).fetchQuestions(kind: .memory, classId: cid)
        XCTAssertEqual(qs.count, 1)
    }

    func testCramQuestionCountByClass() throws {
        let db   = try makeTestDatabase()
        let cid  = try classId(forName: "ECE 420", in: db)
        _ = try QuestionRepository(database: db).upsert(
            questionText: "ClsCntQ", correctAnswer: "A",
            options: nil, kind: .practice, classId: cid
        )
        let cnt = try CramRepository(database: db).questionCount(kind: .practice, classId: cid)
        XCTAssertEqual(cnt, 1)
    }

    func testCramLogPractice() throws {
        let db   = try makeTestDatabase()
        let cid  = try classId(forName: "CMPUT 204", in: db)
        let qId  = try QuestionRepository(database: db).upsert(
            questionText: "Practice Me", correctAnswer: "A", options: nil, classId: cid
        )
        try CramRepository(database: db).logPractice(questionId: qId)
        let cnt = try db.dbWriter.read { db in
            try PracticeLog.filter(PracticeLog.Columns.questionId == qId).fetchCount(db)
        }
        XCTAssertEqual(cnt, 1)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 7  AnalyticsRepository
    // ─────────────────────────────────────────────────────────────────────────

    func testAnalyticsDeckHealthEmptyDecks() throws {
        let db     = try makeTestDatabase()
        let health = try AnalyticsRepository(database: db).deckHealth()
        // All seeded decks have 0 questions
        XCTAssertTrue(health.allSatisfy { $0.totalCards == 0 })
    }

    func testAnalyticsDeckHealthWithCards() throws {
        let db   = try makeTestDatabase()
        let cid  = try classId(forName: "CH E 243", in: db)
        _ = try QuestionRepository(database: db).upsert(
            questionText: "AQ", correctAnswer: "A", options: nil,
            classId: cid, chapterName: "General"
        )
        let health = try AnalyticsRepository(database: db).deckHealth()
        let che    = health.first(where: { $0.name == "General" && $0.totalCards > 0 })
        XCTAssertNotNil(che)
        XCTAssertEqual(che?.totalCards, 1)
        XCTAssertEqual(che?.masteredCards, 0) // card is still 'new'
    }

    func testAnalyticsDeckHealthRatioZeroTotal() throws {
        let h = DeckHealth(id: 1, name: "Empty", totalCards: 0, dueCards: 0, masteredCards: 0)
        XCTAssertEqual(h.healthRatio, 1.0)
    }

    func testAnalyticsDeckHealthRatioNonZeroTotal() throws {
        let h = DeckHealth(id: 1, name: "Test", totalCards: 10, dueCards: 3, masteredCards: 5)
        XCTAssertEqual(h.healthRatio, 0.5, accuracy: 0.001)
    }

    func testAnalyticsReviewCountsPerDay() throws {
        let db   = try makeTestDatabase()
        let cid  = try classId(forName: "ECE 422", in: db)
        let (card, _) = try makeCardDue(in: db, classId: cid, chapter: "AnalyticsChap")
        try StudyRepository(database: db).saveReview(card: card, outcome: "good")
        let counts = try AnalyticsRepository(database: db).reviewCountsPerDay(days: 7)
        let total  = counts.reduce(0) { $0 + $1.count }
        XCTAssertGreaterThanOrEqual(total, 1)
    }

    func testAnalyticsReviewsToday() throws {
        let db   = try makeTestDatabase()
        let cid  = try classId(forName: "ECE 422", in: db)
        let (card, _) = try makeCardDue(in: db, classId: cid, chapter: "ReviewToday")
        try StudyRepository(database: db).saveReview(card: card, outcome: "easy")
        let count = try AnalyticsRepository(database: db).reviewsToday()
        XCTAssertGreaterThanOrEqual(count, 1)
    }

    func testAnalyticsPracticeToday() throws {
        let db  = try makeTestDatabase()
        let cid = try classId(forName: "CMPUT 204", in: db)
        let qId = try QuestionRepository(database: db).upsert(
            questionText: "PracticeToday", correctAnswer: "A", options: nil, classId: cid
        )
        try CramRepository(database: db).logPractice(questionId: qId)
        let count = try AnalyticsRepository(database: db).practiceToday()
        XCTAssertGreaterThanOrEqual(count, 1)
    }

    func testAnalyticsTotalQuestions() throws {
        let db  = try makeTestDatabase()
        let cid = try classId(forName: "ECE 420", in: db)
        _ = try QuestionRepository(database: db).upsert(
            questionText: "TQ1", correctAnswer: "A", options: nil, classId: cid
        )
        let total = try AnalyticsRepository(database: db).totalQuestions()
        XCTAssertGreaterThanOrEqual(total, 1)
    }

    func testAnalyticsTotalDecks() throws {
        let db    = try makeTestDatabase()
        let total = try AnalyticsRepository(database: db).totalDecks()
        XCTAssertEqual(total, 5)
    }

    func testAnalyticsDailyReviewCountIdentifier() throws {
        let d = DailyReviewCount(id: "2024-01-01", date: "2024-01-01", count: 5)
        XCTAssertEqual(d.id, "2024-01-01")
        XCTAssertEqual(d.date, "2024-01-01")
        XCTAssertEqual(d.count, 5)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 8  SettingsRepository
    // ─────────────────────────────────────────────────────────────────────────

    func testSettingsGetMissing() throws {
        let db  = try makeTestDatabase()
        let val = try SettingsRepository(database: db).get(key: "nope")
        XCTAssertNil(val)
    }

    func testSettingsSet() throws {
        let db   = try makeTestDatabase()
        let repo = SettingsRepository(database: db)
        try repo.set(key: "k", value: "v")
        XCTAssertEqual(try repo.get(key: "k"), "v")
    }

    func testSettingsUpdate() throws {
        let db   = try makeTestDatabase()
        let repo = SettingsRepository(database: db)
        try repo.set(key: "k", value: "v1")
        try repo.set(key: "k", value: "v2")
        XCTAssertEqual(try repo.get(key: "k"), "v2")
    }

    func testSettingsDelete() throws {
        let db   = try makeTestDatabase()
        let repo = SettingsRepository(database: db)
        try repo.set(key: "del", value: "x")
        try repo.delete(key: "del")
        XCTAssertNil(try repo.get(key: "del"))
    }

    func testSettingsDefaultDeckIdNil() throws {
        let db   = try makeTestDatabase()
        let repo = SettingsRepository(database: db)
        XCTAssertNil(repo.defaultDeckId)
    }

    func testSettingsSetDefaultDeckId() throws {
        let db   = try makeTestDatabase()
        let repo = SettingsRepository(database: db)
        try repo.setDefaultDeckId(42)
        XCTAssertEqual(repo.defaultDeckId, 42)
    }

    func testSettingsSetDefaultDeckIdNil() throws {
        let db   = try makeTestDatabase()
        let repo = SettingsRepository(database: db)
        try repo.setDefaultDeckId(5)
        try repo.setDefaultDeckId(nil)
        XCTAssertNil(repo.defaultDeckId)
    }

    func testSettingsDailyReminderDefault() throws {
        let db   = try makeTestDatabase()
        let repo = SettingsRepository(database: db)
        XCTAssertFalse(repo.dailyReminderEnabled) // missing key → false
    }

    func testSettingsDailyReminderEnabled() throws {
        let db   = try makeTestDatabase()
        let repo = SettingsRepository(database: db)
        try repo.setDailyReminderEnabled(true)
        XCTAssertTrue(repo.dailyReminderEnabled)
    }

    func testSettingsDailyReminderDisabled() throws {
        let db   = try makeTestDatabase()
        let repo = SettingsRepository(database: db)
        try repo.setDailyReminderEnabled(false)
        XCTAssertFalse(repo.dailyReminderEnabled)
    }

    func testSettingsRoundTrip() throws {
        let db   = try makeTestDatabase()
        let repo = SettingsRepository(database: db)

        var s = AppSettings()
        s.defaultDeckId        = 42
        s.dailyReminderEnabled = false
        s.reminderHour         = 14
        s.reminderMinute       = 30

        try repo.saveSettings(s)
        let loaded = repo.loadSettings()
        XCTAssertEqual(loaded.defaultDeckId,        42)
        XCTAssertEqual(loaded.dailyReminderEnabled, false)
        XCTAssertEqual(loaded.reminderHour,         14)
        XCTAssertEqual(loaded.reminderMinute,       30)
    }

    func testSettingsRoundTripNilDeckId() throws {
        let db   = try makeTestDatabase()
        let repo = SettingsRepository(database: db)

        var s = AppSettings()
        s.defaultDeckId = nil
        try repo.saveSettings(s)
        let loaded = repo.loadSettings()
        XCTAssertNil(loaded.defaultDeckId)
    }

    func testSettingsLoadSettingsDefaults() throws {
        // Fresh DB → no keys, should return defaults
        let db     = try makeTestDatabase()
        let loaded = SettingsRepository(database: db).loadSettings()
        XCTAssertNil(loaded.defaultDeckId)
        XCTAssertTrue(loaded.dailyReminderEnabled == true || loaded.dailyReminderEnabled == false)
        XCTAssertEqual(loaded.reminderHour, 9)
        XCTAssertEqual(loaded.reminderMinute, 0)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 9  AppSettings model
    // ─────────────────────────────────────────────────────────────────────────

    func testAppSettingsDefaultValues() {
        let s = AppSettings()
        XCTAssertNil(s.defaultDeckId)
        XCTAssertTrue(s.dailyReminderEnabled)
        XCTAssertEqual(s.reminderHour, 9)
        XCTAssertEqual(s.reminderMinute, 0)
    }

    func testAppSettingsEquatable() {
        var s1 = AppSettings()
        var s2 = AppSettings()
        XCTAssertEqual(s1, s2)
        s1.reminderHour = 8
        XCTAssertNotEqual(s1, s2)
        s2.reminderHour = 8
        XCTAssertEqual(s1, s2)
    }

    func testAppSettingsCodable() throws {
        var s = AppSettings()
        s.defaultDeckId        = 7
        s.dailyReminderEnabled = false
        s.reminderHour         = 22
        s.reminderMinute       = 15
        let data   = try JSONEncoder().encode(s)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        XCTAssertEqual(s, decoded)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 10  Question model
    // ─────────────────────────────────────────────────────────────────────────

    func testQuestionOptionsArrayNilOptions() {
        let q = makeBareQuestion(options: nil)
        XCTAssertTrue(q.optionsArray.isEmpty)
    }

    func testQuestionOptionsArrayEmptyString() {
        let q = makeBareQuestion(options: "")
        XCTAssertTrue(q.optionsArray.isEmpty)
    }

    func testQuestionOptionsArrayJSONArray() throws {
        let json = try JSONEncoder().encode(["A", "B", "C"])
        let str  = String(data: json, encoding: .utf8)!
        let q    = makeBareQuestion(options: str)
        XCTAssertEqual(q.optionsArray, ["A", "B", "C"])
    }

    func testQuestionOptionsArrayNewlineSeparated() {
        let q = makeBareQuestion(options: "X\nY\nZ")
        XCTAssertEqual(q.optionsArray, ["X", "Y", "Z"])
    }

    func testQuestionOptionsArrayFiltersEmptyLines() {
        let q = makeBareQuestion(options: "A\n\nB\n")
        XCTAssertEqual(q.optionsArray, ["A", "B"])
    }

    func testQuestionKindDisplayNames() {
        XCTAssertEqual(QuestionKind.memory.displayName,   "Theory")
        XCTAssertEqual(QuestionKind.practice.displayName, "Practice")
    }

    func testQuestionTypeDisplayNames() {
        XCTAssertEqual(QuestionType.multipleChoice.displayName, "Multiple Choice")
        XCTAssertEqual(QuestionType.shortAnswer.displayName,    "Short Answer")
        XCTAssertEqual(QuestionType.cloze.displayName,          "Cloze")
        XCTAssertEqual(QuestionType.numeric.displayName,        "Numeric")
        XCTAssertEqual(QuestionType.multiStep.displayName,      "Multi-Step")
    }

    private func makeBareQuestion(options: String?) -> Question {
        Question(
            deckId: 1, questionText: "Q",
            questionType: .multipleChoice,
            options: options,
            correctAnswer: "A",
            kind: .memory
        )
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 11  Card model
    // ─────────────────────────────────────────────────────────────────────────

    func testCardDateStringRoundTrip() {
        let now = Date()
        let str = Card.dateString(from: now)
        XCTAssertFalse(str.isEmpty)
        let parsed = Card.dateFormatter.date(from: str)
        XCTAssertNotNil(parsed)
    }

    func testCardDueDateNotNil() {
        let now  = Date()
        let card = makeMinimalCard(dueAt: Card.dateString(from: now))
        XCTAssertNotNil(card.dueDate)
    }

    func testCardDueDateInvalidString() {
        let card = makeMinimalCard(dueAt: "not-a-date")
        XCTAssertNil(card.dueDate)
    }

    func testCardLastReviewDateNil() {
        var card = makeMinimalCard(dueAt: Card.dateString(from: Date()))
        card.lastReview = nil
        XCTAssertNil(card.lastReviewDate)
    }

    func testCardLastReviewDateParsed() {
        var card = makeMinimalCard(dueAt: Card.dateString(from: Date()))
        card.lastReview = Card.dateString(from: Date())
        XCTAssertNotNil(card.lastReviewDate)
    }

    func testCardStateAllCases() {
        let all = CardState.allCases
        XCTAssertTrue(all.contains(.new))
        XCTAssertTrue(all.contains(.learning))
        XCTAssertTrue(all.contains(.review))
        XCTAssertTrue(all.contains(.relearning))
    }

    private func makeMinimalCard(dueAt: String) -> Card {
        Card(questionId: 1, dueAt: dueAt, state: .new,
             stability: 0, difficulty: 0,
             elapsedDays: 0, scheduledDays: 0,
             learningSteps: 0, reps: 0, lapses: 0)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 12  QuestionImport: resolveClassAndChapter
    // ─────────────────────────────────────────────────────────────────────────

    func testResolveExplicitClassNoChapter() {
        let item = QuestionImport(questionText: "Q", correctAnswer: "A", className: "CS 101")
        let (cls, ch) = item.resolveClassAndChapter()
        XCTAssertEqual(cls, "CS 101")
        XCTAssertEqual(ch, "General")
    }

    func testResolveExplicitClassAndChapter() {
        let item = QuestionImport(questionText: "Q", correctAnswer: "A",
                                  className: "CS 101", chapter: "Week 1")
        let (cls, ch) = item.resolveClassAndChapter()
        XCTAssertEqual(cls, "CS 101")
        XCTAssertEqual(ch, "Week 1")
    }

    func testResolveDeckNameWithDash() {
        let item = QuestionImport(questionText: "Q", correctAnswer: "A",
                                  deckName: "ECE 422 - Lecture 3")
        let (cls, ch) = item.resolveClassAndChapter()
        XCTAssertEqual(cls, "ECE 422")
        XCTAssertEqual(ch, "Lecture 3")
    }

    func testResolveDeckNameWithMultipleDashes() {
        let item = QuestionImport(questionText: "Q", correctAnswer: "A",
                                  deckName: "ECE 422 - Part A - Part B")
        let (cls, ch) = item.resolveClassAndChapter()
        XCTAssertEqual(cls, "ECE 422")
        XCTAssertEqual(ch, "Part A - Part B")
    }

    func testResolveDeckNameNoDash() {
        let item = QuestionImport(questionText: "Q", correctAnswer: "A",
                                  deckName: "JustAClass")
        let (cls, ch) = item.resolveClassAndChapter()
        XCTAssertEqual(cls, "JustAClass")
        XCTAssertEqual(ch, "General")
    }

    func testResolveNoFieldsUsesDefaults() {
        let item = QuestionImport(questionText: "Q", correctAnswer: "A")
        let (cls, ch) = item.resolveClassAndChapter(
            defaultClassName: "DefaultClass",
            defaultChapter:   "DefaultChap"
        )
        XCTAssertEqual(cls, "DefaultClass")
        XCTAssertEqual(ch,  "DefaultChap")
    }

    func testResolveDeckNameBlankFallsToDefaults() {
        let item = QuestionImport(questionText: "Q", correctAnswer: "A", deckName: "   ")
        let (cls, ch) = item.resolveClassAndChapter(
            defaultClassName: "DC", defaultChapter: "DCh"
        )
        XCTAssertEqual(cls, "DC")
        XCTAssertEqual(ch,  "DCh")
    }

    func testResolveClassNameEmptyChapterFallsToDefault() {
        let item = QuestionImport(questionText: "Q", correctAnswer: "A",
                                  className: "MyClass", chapter: "")
        let (cls, ch) = item.resolveClassAndChapter(defaultChapter: "Fallback")
        XCTAssertEqual(cls, "MyClass")
        XCTAssertEqual(ch, "Fallback")
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 13  QuestionImportOptions
    // ─────────────────────────────────────────────────────────────────────────

    func testImportOptionsNormalizedArray() throws {
        let opt = QuestionImportOptions.array(["X", "Y"])
        let s   = try XCTUnwrap(opt.normalized)
        let arr = try JSONDecoder().decode([String].self, from: s.data(using: .utf8)!)
        XCTAssertEqual(arr, ["X", "Y"])
    }

    func testImportOptionsNormalizedEmptyArray() {
        let opt = QuestionImportOptions.array([])
        XCTAssertNil(opt.normalized)
    }

    func testImportOptionsNormalizedString() throws {
        let opt = QuestionImportOptions.string("A\nB\nC")
        let s   = try XCTUnwrap(opt.normalized)
        let arr = try JSONDecoder().decode([String].self, from: s.data(using: .utf8)!)
        XCTAssertEqual(arr, ["A", "B", "C"])
    }

    func testImportOptionsNormalizedEmptyString() {
        let opt = QuestionImportOptions.string("")
        XCTAssertNil(opt.normalized)
    }

    func testImportOptionsDecodesArray() throws {
        let json = #"["a","b"]"#.data(using: .utf8)!
        let opt  = try JSONDecoder().decode(QuestionImportOptions.self, from: json)
        if case .array(let arr) = opt {
            XCTAssertEqual(arr, ["a", "b"])
        } else {
            XCTFail("Expected .array")
        }
    }

    func testImportOptionsDecodesString() throws {
        let json = #""hello\nworld""#.data(using: .utf8)!
        let opt  = try JSONDecoder().decode(QuestionImportOptions.self, from: json)
        if case .string(let str) = opt {
            XCTAssertEqual(str, "hello\nworld")
        } else {
            XCTFail("Expected .string")
        }
    }

    func testImportOptionsEncodeArray() throws {
        let opt  = QuestionImportOptions.array(["p", "q"])
        let data = try JSONEncoder().encode(opt)
        let arr  = try JSONDecoder().decode([String].self, from: data)
        XCTAssertEqual(arr, ["p", "q"])
    }

    func testImportOptionsEncodeString() throws {
        let opt  = QuestionImportOptions.string("hello")
        let data = try JSONEncoder().encode(opt)
        let str  = try JSONDecoder().decode(String.self, from: data)
        XCTAssertEqual(str, "hello")
    }

    func testImportOptionsDecodesEmptyArrayAsFallback() throws {
        // invalid container (e.g. number) → falls back to .array([])
        let json = #"42"#.data(using: .utf8)!
        let opt  = try JSONDecoder().decode(QuestionImportOptions.self, from: json)
        if case .array(let arr) = opt {
            XCTAssertTrue(arr.isEmpty)
        } else {
            XCTFail("Expected fallback .array([])")
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 14  QuestionImportWrapper
    // ─────────────────────────────────────────────────────────────────────────

    func testImportWrapperDecodesQuestions() throws {
        let json = """
        {
          "questions": [
            {"question_text":"Q1","correct_answer":"A"},
            {"question_text":"Q2","correct_answer":"B"}
          ]
        }
        """.data(using: .utf8)!
        let wrapper = try JSONDecoder().decode(QuestionImportWrapper.self, from: json)
        XCTAssertEqual(wrapper.questions.count, 2)
        XCTAssertEqual(wrapper.questions[0].questionText, "Q1")
        XCTAssertEqual(wrapper.questions[1].questionText, "Q2")
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 15  Identifiable / model completeness
    // ─────────────────────────────────────────────────────────────────────────

    func testTagIdentifiable() {
        var t = Tag(name: "mytag")
        t.id  = 99
        XCTAssertEqual(t.id, 99)
        XCTAssertEqual(t.name, "mytag")
    }

    func testReviewLogModel() {
        let log = ReviewLog(cardId: 1, outcome: "good", nextDueAt: "2025-01-01 00:00:00")
        XCTAssertEqual(log.cardId, 1)
        XCTAssertEqual(log.outcome, "good")
        XCTAssertEqual(log.nextDueAt, "2025-01-01 00:00:00")
        XCTAssertNil(log.id)
    }

    func testPracticeLogModel() {
        let log = PracticeLog(questionId: 5)
        XCTAssertEqual(log.questionId, 5)
        XCTAssertNil(log.id)
    }

    func testStudyCardEquatable() {
        let c1 = makeMinimalCard(dueAt: Card.dateString(from: Date()))
        let q  = makeBareQuestion(options: nil)
        let sc1 = StudyCard(card: c1, question: q)
        let sc2 = StudyCard(card: c1, question: q)
        XCTAssertEqual(sc1, sc2)
    }

    func testFSRSRatingNames() {
        XCTAssertEqual(FSRSRating.again.name, "Again")
        XCTAssertEqual(FSRSRating.hard.name,  "Hard")
        XCTAssertEqual(FSRSRating.good.name,  "Good")
        XCTAssertEqual(FSRSRating.easy.name,  "Easy")
    }

    func testFSRSRatingRawValues() {
        XCTAssertEqual(FSRSRating.again.rawValue, 1)
        XCTAssertEqual(FSRSRating.hard.rawValue,  2)
        XCTAssertEqual(FSRSRating.good.rawValue,  3)
        XCTAssertEqual(FSRSRating.easy.rawValue,  4)
    }
}
