# Luma Plugin Guide

This guide explains how to create and register a new plugin for the Luma desktop app.

## Overview

Plugins in Luma are discovered via a remote registry but their implementation lives within the app's codebase. This allows the plugin catalog to be updated dynamically while keeping the core app logic clean.

## Step 1: Define Metadata

First, you need to add your plugin to the catalog.

### 1. Update the Registry
Add a new entry to `.\plugins\registry.json`. Use a unique `id`, a descriptive `name`, and an icon name from Material Icons.

```json
{
  "id": "your-plugin-id",
  "name": "Your Plugin Name",
  "description": "A short description of what your plugin does.",
  "icon": "extension",
  "category": "Utility",
  "version": "1.0.0"
}
```

Add `"requiresAccount": true` if the plugin does nothing without the luma
server (like Cloud Files or Chat). It puts an "Account required" badge on the
marketplace card. The badge is only cosmetic — what actually keeps such a
plugin from running is the compiled-in `AppShell.serverOnlyPlugins` map, which
swaps the page for a `ServerAccountGate` until the device has an approved
account. Add your plugin id there too, since the registry is fetched at
runtime and must not be able to open a gate.

### 2. Create the Manifest
Create a new directory `.\plugins\your-plugin-id\` and add a `manifest.json` file inside it. This should match the fields in the registry.

```json
{
  "id": "your-plugin-id",
  "name": "Your Plugin Name",
  "version": "1.0.0",
  "description": "A short description of what your plugin does.",
  "icon": "extension",
  "category": "Utility"
}
```

### 3. Using the server
Anything that talks to the luma server (cloud storage, shared data, the AI
proxy) must first check `SyncService.serverReady` — true only when this device
is signed in to an **approved** account. Route the requests through
`GatedServerClient` (`lib/sync/server_access.dart`) as well; it refuses to
open a socket while the gate is shut, so a forgotten check can't leak a
connection. See `lib/features/plugins/installed/cloud_files/` for the pattern.

## Step 2: Implement the UI

All plugin code lives in `.\lib\features\plugins\installed\`.

1. Create a directory: `.\lib\features\plugins\installed\your_plugin_id\` (use underscores for the folder name if your ID has hyphens).
2. Create your main page widget, e.g., `your_plugin_id_page.dart`.

Example minimal implementation:

```dart
import 'package:flutter/material.dart';
import '../../../../app/widgets.dart';

class YourPluginPage extends StatelessWidget {
  const YourPluginPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Text('Hello from your new plugin!'),
    );
  }
}
```

## Step 3: Register the Plugin

Finally, you must tell the app how to display your plugin when it is opened.

1. Open `.\lib\app\app_shell.dart`.
2. Import your new page at the top of the file.
3. Find the `_pluginPageFor` static method and add your plugin ID to the switch statement:

```dart
static Widget _pluginPageFor(String pluginId) => switch (pluginId) {
      'qr-code-generator' => const QrCodeGeneratorPage(),
      'file-tree' => const FileTreePage(),
      'your-plugin-id' => const YourPluginPage(), // Add this line
      _ => const LumaEmptyState(
          icon: Icons.extension_off_rounded,
          title: 'Plugin unavailable',
        ),
    };
```

## Testing

1. Run the app: `flutter run -d windows`.
2. Navigate to the **Plugins** section.
3. You should see your plugin in the marketplace.
4. Click **Download** (this simulates an install by recording it in the local SQLite database).
5. Once "installed", your plugin icon will appear in the left navigation rail.
6. Click the icon to open your plugin page.

## Model Viewer GitHub sign-in

For browser sign-in, register a GitHub App with Device Flow enabled and
read-only Contents access. Install the GitHub App on the repositories users
should be able to open. Set the public client ID in the
`MODEL_VIEWER_GITHUB_CLIENT_ID` Actions variable, or pass
`--dart-define=MODEL_VIEWER_GITHUB_CLIENT_ID=<client-id>` to a local Flutter
build. The plugin also accepts fine-grained personal access tokens with
read-only Contents access.

## Mail: Microsoft sign-in

Outlook.com and Microsoft 365 no longer accept passwords from mail apps, so
the Mail plugin signs Outlook accounts in with Microsoft's device-code flow
and logs in to IMAP/SMTP with XOAUTH2. That needs a Microsoft Entra app
registration, and luma has one: **luma Mail**, client ID
`1b8aa315-4c53-4e75-8ae4-d84c5330b779`, built in as the default in
`microsoft_mail_auth.dart`. A client ID is public, not a secret; it only
names the app on Microsoft's consent screen.

The registration lives in the Azure directory of the Luma_inbox Microsoft
account (App registrations → All applications). It allows any work/school
tenant plus personal Microsoft accounts, has public client flows switched on,
and asks for its mail scopes at sign-in, so no API permissions are
pre-configured. Microsoft does not let users in work/school tenants consent to
an unverified multi-tenant app, so Microsoft 365 accounts may need their
admin's approval until the publisher is verified; personal Outlook.com
accounts are not affected.

To point a build at a different registration (a fork, a test app), set the
`MAIL_MICROSOFT_CLIENT_ID` Actions variable or pass
`--dart-define=MAIL_MICROSOFT_CLIENT_ID=<id>`; an empty value falls back to
the built-in ID. A replacement registration needs the same settings: any
organizational directory plus personal accounts, no redirect URI, and
**Authentication → Allow public client flows: Yes**.

Gmail needs nothing here: it signs in with an app password (2-Step
Verification on, then myaccount.google.com/apppasswords).
