# just_audio & ExoPlayer / Media3
-keep class com.ryanheise.just_audio.** { *; }
-keep class com.ryanheise.audioservice.** { *; }
-keep class androidx.media.** { *; }
-keep class androidx.media3.** { *; }
-dontwarn androidx.media3.**

# audio_session
-keep class com.ryanheise.audio_session.** { *; }

# Hive & Serialization
-keep class io.hive.** { *; }
-keepclassmembers class * {
    @org.jetbrains.annotations.NotNull <fields>;
}

# on_audio_query
-keep class com.lucasjosino.on_audio_query.** { *; }

# Flutter Engine & Plugins
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**
