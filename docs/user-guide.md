# Word Editor: how to use it

## Getting documents in and out

- **From the PC:** plug in the iPad and run `./push-doc.sh file.docx`. It appears the next time the app comes to the front.
- **From Mail or Files on the iPad:** "Open in Word Editor".
- **New:** the **+** button on the Documents screen.
- **Out:** in a document, the share button: **Share...**, or **Send to PC** and then `./pull-docs.sh`.

The app keeps its own copy. The file you gave it is never changed. **Deleting the app deletes your documents**: send them out first.

## Reading

Tap a document. **Headings** jumps to a heading, the magnifying glass finds words. It opens where you left it.
For the first few seconds scrolling is a little uneven while the rest of the text is prepared.

## Editing

Tap **Edit**, then tap where you want to type. A **•** before the name means the last change is not yet in the file; it goes by itself.
**Undo** and **Redo** step back by words. **Done** ends editing.

The bar above the keyboard formats the selected text. With nothing selected, bold, italic, colour and the like apply to what you type next.
With a hardware keyboard: Command with B, I, U, Z, F.

## Getting older text back

Share button, **Older versions**. The last five, and the file as you imported it. What you have now is kept when you go back.

## What cannot be edited

Shown in grey or as a picture, and saved exactly as it was: tables, tables of contents, paragraphs with tracked changes, content controls.
Headers, footers, footnote text and comments are not shown, and are kept.

## When something is wrong

- **The app closes at once:** the iPad was restarted. Run Carbon again.
- **"Read only":** the line under the title says why, for example the document is protected or signed.
- **A file is refused:** it is damaged, password protected, or an old `.doc`. Nothing was changed.
## Opening .odt and .rtf files

Word Editor edits .docx. An .odt (LibreOffice) or .rtf file is converted to a new .docx when it arrives, from the Inbox or with "Open in". The title shows "Converting ..." while it works.

Afterwards a message says that you are editing a new copy, that the original file is kept with it unchanged, and what could not be brought over (text boxes, shapes, charts) or was simplified (merged table cells, fields shown as their text). Choose **Open** to read it now.

Files over 20 MB, damaged files and files with a password are not converted; the message says why.
