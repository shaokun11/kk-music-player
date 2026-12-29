# Keep audio_service entry points
-keep class com.ryanheise.audioservice.** { *; }
-dontwarn com.ryanheise.audioservice.**

# Keep Kotlin metadata used by Flutter plugins
-keepattributes *Annotation*, Signature, InnerClasses, EnclosingMethod