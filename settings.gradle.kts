pluginManagement {
    repositories {
        google {
            content {
                includeGroupByRegex("com\\.android.*")
                includeGroupByRegex("com\\.google.*")
                includeGroupByRegex("androidx.*")
            }
        }
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("org.gradle.toolchains.foojay-resolver-convention") version "1.0.0"
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "Nexio课程表"

include(":softglass", ":nexioui")
project(":softglass").projectDir = file("third_party/softglass")
project(":nexioui").projectDir = file("third_party/nexioui")

include(":androidApp")
include(":core")
include(":ui-shared")
include(":desktopApp")
