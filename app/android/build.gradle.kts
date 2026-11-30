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
subprojects {
    project.evaluationDependsOn(":app")
    if (project.path != ":app") {
        project.afterEvaluate {
            val appCompileSdk =
                (rootProject.project(":app").extensions.findByName("android")
                    as? com.android.build.api.dsl.ApplicationExtension)?.compileSdk
            val libAndroid =
                project.extensions.findByName("android")
                    as? com.android.build.api.dsl.LibraryExtension
            if (appCompileSdk != null && libAndroid != null &&
                (libAndroid.compileSdk == null || libAndroid.compileSdk!! < appCompileSdk)
            ) {
                libAndroid.compileSdk = appCompileSdk
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
