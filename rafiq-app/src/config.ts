// خادم رفيق السفر الافتراضي (دالة Supabase). يمكن تغييره وقت البناء بـ EXPO_PUBLIC_SERVER_URL
// أو من داخل التطبيق: «بياناتي وأهلي ← خادم المتابعة».
export const DEFAULT_SERVER_URL =
  process.env.EXPO_PUBLIC_SERVER_URL || 'https://ctzemddlqhtezkuxiixx.supabase.co/functions/v1/rafiq';
