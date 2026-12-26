# Keep Kotlinx Serialization and Room classes
-keepattributes *Annotation*, InnerClasses
-keepclassmembers class kotlinx.serialization.json.** { *; }
-keepclassmembers class * extends androidx.room.RoomDatabase { *; }
