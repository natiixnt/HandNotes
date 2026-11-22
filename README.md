# HandNotes

A macOS app for handwritten notes, built with SwiftUI and PencilKit.

## What it does

- Notebooks and folders with multiple pages per notebook
- Page templates: blank, lined, graph, dotted, Cornell, music and isometric
- Shape recognition: rough lines, circles and triangles are turned into clean shapes
- Handwriting search: text recognition with the Vision framework
- Audio recordings attached to notes, with speech transcription
- PDF import (annotate existing documents) and PDF export

Notes are stored locally in `~/Library/Application Support/CarNotes`.

## Requirements

- macOS 14 or newer
- Xcode 15 or newer (Swift 5.9)

## Run

```sh
git clone https://github.com/natiixnt/HandNotes.git
cd HandNotes
swift run CarNotes
```

You can also open `Package.swift` in Xcode and run the `CarNotes` target. The executable is still named CarNotes, the working name of the project.
