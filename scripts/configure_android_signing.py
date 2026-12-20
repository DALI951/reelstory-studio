#!/usr/bin/env python3
"""Patch Flutter's generated Android app/build.gradle(.kts) to use key.properties release signing."""

from __future__ import annotations

import sys
from pathlib import Path


def patch_kts(gradle_file: Path) -> None:
    text = gradle_file.read_text(encoding="utf-8")
    if "key.properties" in text:
        return

    imports_block = (
        "import java.util.Properties\n"
        "import java.io.FileInputStream\n\n"
    )
    props_loader = (
        "val keystoreProperties = Properties()\n"
        "val keystorePropertiesFile = rootProject.file(\"key.properties\")\n"
        "if (keystorePropertiesFile.exists()) {\n"
        "    keystoreProperties.load(FileInputStream(keystorePropertiesFile))\n"
        "}\n\n"
    )
    text = imports_block + props_loader + text

    signing_snippet = """    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties.getProperty("keyAlias")
            keyPassword = keystoreProperties.getProperty("keyPassword")
            storeFile = keystoreProperties.getProperty("storeFile")?.let { file(it) }
            storePassword = keystoreProperties.getProperty("storePassword")
        }
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }"""

    old_block = """    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }"""

    if old_block in text:
        text = text.replace(old_block, signing_snippet)
    else:
        text = text.replace(
            'signingConfig = signingConfigs.getByName("debug")',
            'signingConfig = if (keystorePropertiesFile.exists()) signingConfigs.getByName("release") else signingConfigs.getByName("debug")',
        )
        if 'create("release")' not in text:
            text = text.replace(
                "    buildTypes {",
                """    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties.getProperty("keyAlias")
            keyPassword = keystoreProperties.getProperty("keyPassword")
            storeFile = keystoreProperties.getProperty("storeFile")?.let { file(it) }
            storePassword = keystoreProperties.getProperty("storePassword")
        }
    }

    buildTypes {""",
                1,
            )

    gradle_file.write_text(text, encoding="utf-8")
    print(f"Patched Kotlin Gradle release signing in {gradle_file}")


def patch_groovy(gradle_file: Path) -> None:
    text = gradle_file.read_text(encoding="utf-8")
    if "key.properties" in text:
        return

    loader = """def keystoreProperties = new Properties()
def keystorePropertiesFile = rootProject.file('key.properties')
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(new FileInputStream(keystorePropertiesFile))
}

"""
    text = loader + text
    signing_block = """    signingConfigs {
        release {
            keyAlias keystoreProperties['keyAlias']
            keyPassword keystoreProperties['keyPassword']
            storeFile keystoreProperties['storeFile'] ? file(keystoreProperties['storeFile']) : null
            storePassword keystoreProperties['storePassword']
        }
    }

    buildTypes {"""

    text = text.replace("    buildTypes {", signing_block, 1)
    text = text.replace(
        "signingConfig = signingConfigs.debug",
        "signingConfig = keystorePropertiesFile.exists() ? signingConfigs.release : signingConfigs.debug",
    )
    text = text.replace(
        "signingConfig signingConfigs.debug",
        "signingConfig keystorePropertiesFile.exists() ? signingConfigs.release : signingConfigs.debug",
    )
    gradle_file.write_text(text, encoding="utf-8")
    print(f"Patched Groovy Gradle release signing in {gradle_file}")


def main() -> int:
    app_dir = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("app")
    kts = app_dir / "android" / "app" / "build.gradle.kts"
    groovy = app_dir / "android" / "app" / "build.gradle"
    if kts.exists():
        patch_kts(kts)
        return 0
    if groovy.exists():
        patch_groovy(groovy)
        return 0
    raise FileNotFoundError(f"No Android build.gradle(.kts) found under {app_dir}")


if __name__ == "__main__":
    sys.exit(main())
