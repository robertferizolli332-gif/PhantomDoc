# PhantomDoc

**A local-first iOS app for placing an encrypted message after a photo PDF's end marker.**

PhantomDoc creates a normal, viewable, single-page photo PDF and appends an authenticated encrypted message to the PDF data. Open the PDF in PhantomDoc again to recover the message with the password.

> **Status:** The app source and build configuration are on the `validation/ios-build-20261229` branch. The CodeMagic workflow currently packages an **unsigned** IPA; signing is required before iOS will install it.

## What it does

### Create

1. Enter a message and password.
2. Select a photo.
3. Generate and share the Phantom PDF.

The photo fills a PDF page. The message is encrypted locally with AES-GCM and stored after the PDF's `%%EOF` marker, so it is not visible on the page.

### Decrypt

1. Select the Phantom PDF in the app.
2. Enter the password used to create it.
3. View the recovered message.

The app looks for the `PHANTOM_START` marker and authenticates/decrypts the bytes that follow it. A wrong password or modified payload will not decrypt successfully.

## Privacy and security

- Photo selection, encryption, PDF creation, and extraction happen on-device. PhantomDoc does not upload documents or messages.
- AES-GCM provides encryption and tamper detection. The key is derived as `SHA256(password)` to match the current implementation.
- **Use a long, unique password.** SHA-256 is fast and unsalted here; it is not a password-hardening function, so weak passwords can be guessed offline.
- The payload is concealed from ordinary PDF viewing, **not made undetectable**. Anyone inspecting the PDF's raw bytes can find the marker. PDF editors or sharing services may remove trailing bytes and destroy the payload.
- The shareable PDF is written to temporary storage and removed after the share sheet closes.

PhantomDoc is a proof-of-concept concealment format, not a substitute for a reviewed secure-messaging system.

## Build locally

Requirements:

- Xcode with the iOS 15.0 SDK or newer
- No third-party packages or CocoaPods

Open `PhantomDoc.xcodeproj`, select the `PhantomDoc` scheme, choose an iOS Simulator, and run. The project deployment target is iOS 15.0.

## Build with CodeMagic

The repository-root [`codemagic.yaml`](codemagic.yaml) defines the `PhantomDoc iOS (unsigned IPA)` workflow. In CodeMagic, select the `validation/ios-build-20261229` branch and scan for the configuration file.

The workflow builds for iOS and packages `PhantomDoc-unsigned.ipa` as a CodeMagic artifact. **That unsigned IPA cannot be installed on a device as-is.** To sideload it, configure an Apple signing certificate and a matching provisioning profile in CodeMagic, then use a signing/export workflow.

## Project layout

```text
Sources/PhantomDoc/
  PhantomDocApp.swift
  ContentView.swift
  ImagePicker.swift
  DocumentPicker.swift
  PhantomEngine.swift
  ShareSheet.swift
PhantomDoc.xcodeproj/
codemagic.yaml
```

The app uses SwiftUI, PhotosUI, CryptoKit, UIKit, and UniformTypeIdentifiers from Apple's SDKs.
