allprojects {
    repositories {
        google()
        mavenCentral()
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
// Some plugins (file_picker) still compile against API 34, but
// flutter_plugin_android_lifecycle now requires 36+. Compile every Android
// plugin against 36 (installed). This changes only the compile SDK, not the
// app's minSdk or targetSdk. Registered before evaluationDependsOn so the
// hook is in place before :app forces plugin evaluation.
subprojects {
    afterEvaluate {
        if (plugins.hasPlugin("com.android.library")) {
            (extensions.findByName("android") as? com.android.build.gradle.BaseExtension)
                ?.compileSdkVersion(36)
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
