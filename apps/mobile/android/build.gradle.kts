allprojects {
    repositories {
        google()
        mavenCentral()
        // TikTok publishes its App Events SDK only through JitPack
        // (TikTokAdMeasurement.kt). Gradle may fetch nothing else from there.
        maven {
            url = uri("https://jitpack.io")
            content { includeGroup("com.github.tiktok") }
        }
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
