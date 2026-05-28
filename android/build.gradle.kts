// Root build.gradle.kts
rootProject.layout.buildDirectory.set(file("../build"))
subprojects {
    project.layout.buildDirectory.set(file("${rootProject.layout.buildDirectory.get()}/${project.name}"))
}

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

subprojects {
    project.configurations.all {
        resolutionStrategy.eachDependency {
            // บังคับเวอร์ชัน Kotlin ให้เสถียร
            if (requested.group == "org.jetbrains.kotlin") {
                useVersion("2.1.0")
            }
            // ลดเวอร์ชัน androidx ที่บังคับ AGP 8.9.1 เพื่อความเสถียร
            if (requested.group == "androidx.activity") {
                useVersion("1.9.3")
            }
            if (requested.group == "androidx.core") {
                useVersion("1.15.0")
            }
            if (requested.group == "androidx.browser") {
                useVersion("1.8.0")
            }
            if (requested.group == "androidx.navigation") {
                useVersion("2.8.5")
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.buildDir)
}
