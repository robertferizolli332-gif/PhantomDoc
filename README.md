# DocuFlow

**A calm, local-first PDF library with a device-protected notes vault.**

DocuFlow helps you import and read PDFs, turn a selected photo into a PDF, and keep encrypted notes in a clearly named companion file. Notes are not embedded in or concealed inside the PDF.

> **Current version:** `main` contains the maintained DocuFlow app and CodeMagic workflow. The `validation/ios-build-20261229` branch is an earlier prototype; use `main` when connecting or building the current app.

## Features

- Import PDFs from Files and keep a local library.
- Read PDFs with page navigation and text search, using PDFKit.
- Create a single-page PDF from a photo selected with Apple's photo picker.
- Share PDFs through the system share sheet.
- Protect the Encrypted Notes screen with a six-digit PIN and persistent attempt delays.
- Encrypt notes with AES-GCM using a random 256-bit key stored in the iOS Keychain.
- Save notes as versioned `.docuflow-note` companion files alongside PDFs.

## How encrypted notes work

The PIN gates the app's notes screen; it is not used as the encryption key. DocuFlow generates a random AES key and stores it in the device-only Keychain. Each note is authenticated and encrypted with AES-GCM, then saved as a separate JSON companion file with a visible format identifier and version.

This is a **device-local vault**, not a portable password-encrypted archive. A copied companion file cannot be decrypted on another device because that device does not have the original Keychain key. Reinstalling the app or losing the device may make these notes unrecoverable. Keep separate backups of source PDFs and consider this limitation before storing important information.

## Build locally

Requirements:

- Xcode with an iOS 15 SDK or newer
- XcodeGen (`brew install xcodegen`)
- No third-party Swift packages or CocoaPods

Generate and open the project:

```sh
xcodegen generate --spec project.yml
open DocuFlow.xcodeproj
```

Select the `DocuFlow` scheme and an iOS Simulator or connected device. The deployment target is iOS 15.0.

## CodeMagic

The root [`codemagic.yaml`](codemagic.yaml) installs XcodeGen, generates the project, builds an unsigned Release app, and packages `build/ios/ipa/DocuFlow.ipa` as a build artifact.

The IPA is unsigned and cannot be installed on a device as-is. Configure Apple code signing in CodeMagic for a sideloadable build. Never commit signing certificates, provisioning profiles, or passwords to this repository.

## Privacy

DocuFlow processes documents and notes locally. It does not upload content to a server. The companion note's JSON header identifies it as a DocuFlow encrypted note; it is an ordinary visible file, not hidden PDF data.

## Source layout

```text
Sources/DocuFlow/
  DocuFlowApp.swift
  ContentView.swift
  PDFViewerScreen.swift
  EncryptedNotesView.swift
  PDFCryptoService.swift
  Pickers.swift
project.yml
codemagic.yaml
```

The app uses Apple's SwiftUI, PDFKit, PhotosUI, CryptoKit, Security, UIKit, and UniformTypeIdentifiers frameworks.
