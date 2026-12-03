# मालिक के लिए बचे काम (Owner checklist)

जो काम कोड/दस्तावेज़ से हो सकते थे, वे हो चुके हैं। नीचे सिर्फ़ वे काम हैं जिनके लिए आपका खाता, पैसा, फ़ैसला या असली दस्तावेज़ चाहिए।

## A. खाते और सेटअप
- [x] Supabase प्रोजेक्ट बना (ref `ozyacxbjiqtplpknklbx`, region Sydney)। असली यूज़र्स से पहले Pro ($25/माह) पर विचार करें — Free में backup नहीं है और 7 दिन बिना उपयोग पर project रुक जाता है।
- [x] Database migrations और 4 Edge Functions deploy हो गए (IMPLEMENTATION_REPORT.md देखें)।
- [ ] Google Cloud में OAuth consent screen + "Web application" client बनाकर Supabase → Auth → Providers → Google में डालें; Redirect URLs जोड़ें।
- [ ] पहला Super Admin: `scripts/bootstrap-super-admin.sql`।

## B. Android रिलीज़
- [ ] अपने कंप्यूटर पर `scripts/create-android-keystore.sh` चलाएँ; keystore और पासवर्ड का बैकअप रखें।
- [ ] `apps/student_flutter/env/prod.json` में Supabase URL + anon key डालें, फिर APK/AAB बनाएँ।
- [ ] ऐप का आइकॉन बदलें (अभी Flutter का default है); असली फ़ोन पर टेस्ट करें।
- [ ] Play Store पर डालना हो तो $25 एक बार; listing का मसौदा: docs/release/PLAY_STORE_LISTING_DRAFT.md।

## C. Admin panel
- [ ] `npm run build` करके Cloudflare Pages/Netlify पर डालें (`_headers`, `_redirects` पहले से तैयार)।

## D. कानूनी
- [ ] docs/legal/PRIVACY_POLICY_DRAFT.md और TERMS_DRAFT.md में खाली जगहें भरें, वकील से जँचवाएँ, किसी public URL पर डालें।

## E. असली कंटेंट (सबसे ज़रूरी)
- [ ] docs/research/UKSSSC_SOURCE_LEADS_2026-12.md में मिली विज्ञप्तियों (85, 86, 87/2026) के **official PDF** sssc.uk.gov.in से डाउनलोड करें।
- [ ] Source Registry में डालें → stream/pattern/syllabus बनाएँ → दूसरे व्यक्ति से approve कराएँ → प्रश्न जोड़ें।

## F. आपके फ़ैसले (docs/DECISIONS.md)
- [ ] बार-बार ऐप छोड़ने पर auto-submit या सिर्फ़ चेतावनी
- [ ] पुराने पेपर (PYQ) पूरे छापने का अधिकार
- [ ] answer key बदलने पर पुराने रिज़ल्ट का क्या हो
- [ ] ऐप का अंतिम नाम/ID (`app.ukexamprep.student`)

## G. AI ऑटोमेशन (human-less मोड)
- [x] AI keys सिर्फ़ Supabase secrets में डाली गईं (app/repo में नहीं)।
- [x] हर 10 मिनट cron: AI सवाल बनाता है, दो अलग AI मॉडल जाँचते हैं, दोनों सहमत हों तो ही प्रकाशित।
- [x] छात्र ऐप में ऐसे सवालों पर "AI अभ्यास प्रश्न" का निशान।
- [x] 3 छात्र किसी AI सवाल को रिपोर्ट करें तो वह अपने-आप हट जाता है।
- [ ] **जो API keys chat में भेजी थीं, उन्हें हर provider की साइट पर बदलें (rotate)** और नई keys Supabase Dashboard → Edge Functions → Secrets में डालें।
- [ ] कभी-कभी कुछ सवाल खुद देख लें (Admin → Questions → content type AI_PRACTICE)।
- नियम: docs/AI_CONTENT_POLICY.md
