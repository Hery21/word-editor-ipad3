# Word for iOS: detailed readings

The raw findings from the two Word IPA files, saved so a session **without the files** can use them. Conclusions are in `ANALYSIS.md`. Decisions are in `PLAN.md`.

- **Read from:** Word 2.0.2 (April 2017, code encrypted) and Word 2.89 (September 2024, readable). Read as data on Dec 22 2026, never run, never decompiled.
- **What this holds:** names, counts and measurements. It holds **no Word code, artwork, fonts or interface text**, and none may be added.
- **How to use it:** as a list of what a mature editor offers and what Microsoft called it. A name shows that a feature exists, **not how it behaves**. Build behaviour from the public standard and our own tests.
- **†** marks what is in 2.89 but not in 2.0.2.

## 1. Commands, by our phases

From the toolbar command table: 957 commands in 2.0.2, 1,205 in 2.89 (265 added, 17 removed). Names are Word's internal ones.

### Phase 3, viewer

| Feature | Commands |
|---|---|
| Views | `PageLayoutView`, `WebScalingView` (reflowing), `TogglePrintLayoutHeroCommand`†, `PageWidth`, `ZoomIn`†, `ZoomOut`† |
| Reading mode, switch to editing | `EnterMobileConsumptionView`†, `MobileConsumptionViewEditButton`†, `EditModeFABKeyboard`† |
| Find, headings, links | `Find`, `DocumentHeadings`†, `ViewHyperlink` |
| Reading comfort | `DarkModeOn`†, `DarkModeOff`†, `LearningToolsTextSpacing`†, `LearningToolsWebViewColumnWidthNarrow`†, `LearningToolsWebViewPageColorSepia`† |

### Phase 4, text editing

| Feature | Commands |
|---|---|
| Basics | `Undo`, `Redo`, `Cut`, `Copy`, `Paste`, `SelectAll`, `SelectWord`, `Delete`†, `Backspace`†, `InsertTab`, `NewLine` |
| Paste choices | `PasteSourceFormatting`, `PasteMergeFormatting`, `PasteDestinationStyle`, `PasteTextOnly`, `PasteAsPicture`, `PasteContinueList`, `PasteNewList` |
| Spelling | `SpellingShowErrors`, `FixSpellingSuggest`, `FixSpellingIgnore`, `FixSpellingAdd`, `NoSpellingSuggestions`, `ProofingTools` |
| Replace, look up | `Replace`†, `DictionaryDefine` |
| Saving | `Save`, `SaveAs`, `FileSaveAndClose`, `HistoryOpen`†, `HistoryRestore`†, `HistoryCopy`† |
| Hardware keyboard selection | `MSWordCharLeftExtend`, `MSWordWordRightExtend`, `MSWordLineDownExtend`, `MSWordParaUpExtend`, `MSWordStartOfLineExtend`†, `MSWordEndOfDocExtend`† |

### Phase 5, formatting

| Feature | Commands |
|---|---|
| Characters | `Bold`, `Italic`, `Underline`, `DoubleUnderline`†, `WordUnderline`†, `Strikethrough2`, `Subscript`, `Superscript`, `AllCaps`†, `SmallCaps`†, `Clear` (clear formatting), `GalChangeCase`, `FormatPainter`† |
| Font and colour | `FontCombo`, `FontSizeCombo`, `ColorPickerFont`, `ColorPickerHighlight` |
| Styles | `UxGalWordQuickFormats`, `TextStyleGallery`, `MSWordNormalStyle`, `MSWordApplyHeading1`, `MSWordApplyHeading2`, `MSWordApplyHeading3` |
| Alignment | `LeftJustify`, `Centered`, `RightJustify`, `FullJustify` |
| Spacing and indents | `LineSpacing`, `Indent`, `Outdent`, `IndentSpecialFirstLine`†, `IndentSpecialHanging`†, `MSWordOpenParaAbove`† and `MSWordCloseParaAbove`† (space before on and off) |
| Lists | `Bullets`, `Numbering`, `UxGalWordBullets`, `UxGalWordNumbering`, `ListIndent`, `ListOutdent` |
| Paragraph borders, shading | `BoxBorder`†, `NoBorder`†, `WordTopBorder`†, `ColorPickerShading` |
| Links, pictures | `WebInsertHyperlink`, `InsertPicture`, `InsertPictureFromCamera`, `ResetPictureSize`, `ChangePicture`, `Crop`, `AltTextPane` |
| Text around pictures | `TextWrapInline`, `TextWrapSquare`, `TextWrapTight`, `TextWrapThrough`, `TextWrapTopBottom`, `TextWrapBehind`, `TextWrapFront` |
| Breaks | `GalBreaksPage`, `GalBreaksColumn`, `GalBreaksTextWrap`, `GalBreaksNextPage`, `GalBreaksContinuous`, `GalBreaksEvenPage`, `GalBreaksOddPage`, `CreateBlankPage`† |

### Phase 7, pages and PDF

| Feature | Commands |
|---|---|
| Page setup | `UxGalPageMargins`, `MarginsAdvancedOptions`†, `UxGalPageOrientation`, `Portrait`, `Landscape`, `GalPageSize`, `GalColumns`, `PageBorders`† |
| Headers and numbers | `HeaderAndFooter`, `InsertHeader`†, `InsertFooter`†, `HeadFootDiffFirstPage`, `HeadFootDiffOddEvenPage`, `PageNumbers`, `MSWordFormatPageNumber`, `IncludePageCount` |
| Output | `Print`† |

### Phase 8, tables

| Feature | Commands |
|---|---|
| Insert, delete | `InsertTableDefault`, `InsertRowsAbove`, `InsertRowsBelow`, `InsertColumnsLeft`, `InsertColumnsRight`, `DeleteRows`, `DeleteColumns`, `DeleteTable` |
| Cells | `MergeCells`, `SplitCells`, `MSWordNextCell`†, `MSWordPrevCell`†, `AlignTableCellTop`, `AlignTableCellVerticalCenter`, `AlignTableCellBottom` |
| Size | `TableAutoFitContent`, `TableAutoFitWindow`, `TableAutoFitNormal`, `SpinnerTableRowHeight`, `SpinnerTableColumnWidth`, `DistributeRow`, `DistributeColumn` |
| Looks | `UxGalWordTableStyles`, `WordTableStylesBandedColumns`, `TableHeadings` (repeat the heading row) |

### Phase 9, optional

| Feature | Commands |
|---|---|
| Comments | `NewComment`, `ReplyToComment`, `MarkCommentDone`†, `DeleteComment`, `NextAcetateBubble`, `PrevAcetateBubble` |
| Tracked changes | `RevisionsTrackChanges`, `RevisionsTrackMine`†, `RevisionsTrackEveryone`†, `AcceptRevision`, `RejectRevision`, `AcceptAndAdvance`, `RejectAndAdvance`, `AcceptAllChangesInDoc`, `RejectAllChangesInDoc` |
| Ways to show changes | `MarkupFinal`, `MarkupOriginal`, `MarkupFinalMarkup`, `MarkupSimpleMarkup`† |
| Notes, contents | `Footnote`, `MSWordInsertEndnoteNow`, `MSWordInsertTableOfContents`†, `UpdateTOC`† |
| Read aloud | `ReadAloud`†, `PlayReadAloud`†, `PauseReadAloud`†, `ReadAloudNextPara`†, `ReadAloudPrevPara`†, `ReadAloudSpeechRateSlider`† |

### What we leave out

Charts (189 commands in 2.89), shapes (150), picture styles, 3D models, SVG, SmartArt, ink, equations, co-authoring conflicts, sensitivity labels, add-ins, Copilot, subscription prompts.

## 2. Toolbar tabs

| Version | Always there | Appear with a selection |
|---|---|---|
| 2.0.2 | Home, Insert, Layout, Review, View, Draw | Table layout, picture, drawing, chart, SmartArt |
| 2.89 adds | References, Reading tools | SVG, 3D model |

## 3. Toolbar sizes (2.0.2, iPad, in points)

The iPad 3 screen is 768 x 1024 points.

| | Portrait, 768 wide | Landscape, 1024 wide |
|---|---|---|
| Whole toolbar height | 122 | 114 |
| Title and tab area | 76 | 68 |
| Tab bar starts at | 47 | 35 |
| Button row height | 46 | 46 |
| Undo and save row height | 24 | 25 |

**For us (inferred):** one button row of about 46 points is what Word fits on this screen size. Ours sits above the keyboard, where height is scarcer, so a single row is right.

## 4. How the editing screen is built (2.89 class names)

| Part | Classes |
|---|---|
| Document screen | `WDDocumentCanvasViewController`, `WDContentHostView`, `WDScrollingContentHostView` |
| Text input | `TIDTextInputDriverView`, `TIDTextInputDriverHostView`, `TIDTextInputTokenizer`, `TIDTextSelectionRect`, `AirspaceEditableView` |
| Selection | `CUITextSelectionHandle`, `CUILoupe` |
| Find | `CUIFindBarViewController`, `CUIFindBarResultContext` |
| Headings | `WDHeadingPaneController`, `WDDetectedHeadingsToggle`, `WDEmptyHeadingsPaneView` |
| Ruler | `WDRuler`, `WDRulerMarkerInfo`, `CUIRulerView` |
| Other panels | `WDWordCountViewController`, `WDInsertCustomTableViewController`, `WDPageBorderMainViewController` |

`UITextInput` methods it implements, which is **the list to cover if Phase 0 ends in plan C**:

`insertText:`, `deleteBackward`, `insertText:alternatives:style:`, `setMarkedText:selectedRange:`, `unmarkText`, `setMarkedTextStyle:`, `textInRange:`, `replaceRange:withText:`, `caretRectForPosition:`, `firstRectForRange:`, `selectionRectsForRange:`, `closestPositionToPoint:`, `closestPositionToPoint:withinRange:`, `positionFromPosition:offset:`, `positionFromPosition:inDirection:offset:`, `insertDictationResult:`, `insertDictationResultPlaceholder`, `beginFloatingCursorAtPoint:`, `tokenizer`, `inputDelegate`

The code also contains method names from other libraries, so this list may include a few that are not the document view's own.

## 5. Saving and recovery (2.89 setting names)

`AutoSaveIdleToSaveTimeMicroseconds`, `AutoSaveIdleDurationTimeMicroseconds`, `AutoSaveIdleCooldownTimeMicroseconds`, `AutosaveInterval`, `AutorecoveryInterval`, `CheckRecoveryDataFunc`, `CanUserSaveRecoveryDocument`

They suggest: save after a pause, wait between saves, keep recovery data and check it on opening. The actual time values were **not found**. The 2 s and 15 s in our plan are our own.

## 6. File types

| Type | 2.0.2 | 2.89 | Us |
|---|---|---|---|
| `.docx` | yes | yes | edit |
| `.dotx`, `.docm`, `.dotm` | yes | yes | `.docm` read-only, others later |
| `.doc`, `.dot` | yes | yes | no |
| `.odt` | yes | yes | optional |
| `.pdf` | no | yes | export only |

Type identifiers for "Open in...": `org.openxmlformats.wordprocessingml.document` for `.docx`, `org.openxmlformats.wordprocessingml.template` for `.dotx`, `org.openxmlformats.wordprocessingml.document.macroenabled` for `.docm`. Word also registers the same names starting with `com.microsoft.word.`, so some apps may use them.

## 7. System parts used

| | 2.0.2 (armv7 half) | 2.89 |
|---|---|---|
| Needs | iOS 9.0 | iOS 16.0, arm64 |
| Imported functions and classes | 2,447 | 5,825 |
| Drawing | OpenGL ES (80 functions), Core Text (70), Core Graphics (217) | Metal, Core Text (92), Core Graphics (243) |
| Documents | libxml2 (28), SQLite (38), zlib | libxml2 (25), SQLite (53), zlib |
| PDF export, printing | `CGPDFContext`, `UIPrintInteractionController` | the same, plus PDFKit |
| Apple's text system | `UITextView` is linked, `NSLayoutManager` is not | both are linked; where they are used is unknown |

**Bundled fonts, both versions:** Arial, Arial Narrow, Arial Black, Calibri, Calibri Light, Tahoma, Segoe UI Symbol, Symbol, Wingdings 1 to 3. Expect documents to ask for these. Our substitutes: Carlito for Calibri, iOS's own Arial.

## 8. WordCraft files worth reading

Public at `github.com/storytold/wordcraft`, MIT or Apache-2.0, version 0.21.0 on Dec 22 2026. Use as a reference for hard rules, by file name. **I listed these files but did not read them.**

| For | Where |
|---|---|
| Styles, inheritance, toggles | `crates/doc/src/styles.rs`, `resolve.rs`, `props/char_props.rs`, `props/para_props.rs` |
| List numbering | `crates/doc/src/numbering.rs` |
| Sections, tables | `crates/doc/src/section.rs`, `table.rs` |
| What it keeps without understanding | `crates/doc/src/kept.rs`, `crates/docx/tests/it/passthrough.rs` |
| Safe saving | `crates/engine/src/io/safe_save.rs` |
| Round-trip and damaged-file tests | `crates/docx/tests/it/roundtrip.rs`, `malformed.rs` |
| Small faulty `.docx` samples | `crates/validate/corpus/calibration/` |

The `.docx` reader itself lives in a separate repository, `storytold/craft-libs` (`craft-docx`).

## 9. The files themselves

Not in this repo and must never be. To confirm a copy is the same one:

| Version | SHA-256 |
|---|---|
| 2.0.2 | `cf254cd35c962a4873ea522251cef36f131ee5542177b820635d49510ed49c53` |
| 2.89 | `f8bf24ce11aad153323df7b95ac08b0592686cac7d59ed51f4ad7008558c1fbf` |
