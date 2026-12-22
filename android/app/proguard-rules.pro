# ML Kit text recognition: শুধু Latin script ব্যবহার হয়। অন্য script-এর
# optional class গুলো plugin-এ reference থাকলেও APK-তে নেই — R8-কে
# সেগুলোর জন্য থামতে বারণ করা হলো।
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
