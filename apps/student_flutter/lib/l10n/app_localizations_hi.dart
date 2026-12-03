// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Hindi (`hi`).
class AppLocalizationsHi extends AppLocalizations {
  AppLocalizationsHi([String locale = 'hi']) : super(locale);

  @override
  String get appTitle => 'UKSSSC तैयारी (अनौपचारिक)';

  @override
  String get unofficialNotice =>
      'स्वतंत्र अभ्यास ऐप। UKSSSC से संबद्ध या अनुमोदित नहीं।';

  @override
  String get welcomeTitle => 'सत्यापित सामग्री से तैयारी करें';

  @override
  String get welcomeBody =>
      'आपकी लक्षित भर्ती के लिए मॉक टेस्ट और नोट्स। सामग्री केवल स्रोत-सत्यापन के बाद दिखाई जाती है।';

  @override
  String get getStarted => 'शुरू करें';

  @override
  String get emailLabel => 'ईमेल पता';

  @override
  String get sendCode => 'ईमेल पर साइन-इन लिंक भेजें';

  @override
  String get codeLabel => 'ईमेल वाला कोड (केवल यदि ईमेल में दिखे)';

  @override
  String get verify => 'सत्यापित करें और आगे बढ़ें';

  @override
  String get codeSent =>
      'इसी फ़ोन पर अपना ईमेल खोलें और साइन-इन लिंक पर टैप करें। ऐप खुलकर अपने-आप लॉगिन हो जाएगा। (यदि ईमेल में कोड हो, तो नीचे डालें।)';

  @override
  String get signInFailed => 'साइन-इन विफल। कोड जाँचकर पुनः प्रयास करें।';

  @override
  String get consentText =>
      'मैंने गोपनीयता सूचना पढ़ ली है। केवल मेरा नाम, वैकल्पिक ज़िला, चुनी गई परीक्षाएँ और टेस्ट गतिविधि संग्रहीत होती है।';

  @override
  String get privacyNotice => 'गोपनीयता सूचना';

  @override
  String get signOut => 'साइन आउट';

  @override
  String get retry => 'पुनः प्रयास';

  @override
  String get cancel => 'रद्द करें';

  @override
  String get save => 'सहेजें';

  @override
  String get close => 'बंद करें';

  @override
  String get errorGeneric => 'कुछ गड़बड़ हो गई।';

  @override
  String get networkError =>
      'कनेक्शन नहीं है। इंटरनेट जाँचकर पुनः प्रयास करें।';

  @override
  String get navHome => 'होम';

  @override
  String get navPractice => 'अभ्यास';

  @override
  String get navNotes => 'नोट्स';

  @override
  String get navPerformance => 'प्रदर्शन';

  @override
  String get navProfile => 'प्रोफ़ाइल';

  @override
  String get selectStreams => 'अपनी लक्षित परीक्षाएँ चुनें';

  @override
  String get searchStreams => 'भर्ती या पद खोजें';

  @override
  String get noStreams =>
      'अभी कोई प्रकाशित परीक्षा नहीं। आधिकारिक अधिसूचना सत्यापित होने के बाद परीक्षाएँ दिखेंगी।';

  @override
  String get patternVerified => 'अधिसूचना से पैटर्न सत्यापित';

  @override
  String get patternAwaiting => 'पैटर्न सत्यापन लंबित';

  @override
  String notificationRef(String ref) {
    return 'अधिसूचना: $ref';
  }

  @override
  String get notSpecified => 'उल्लेखित नहीं';

  @override
  String get noStreamSelected => 'शुरू करने के लिए कम से कम एक परीक्षा चुनें।';

  @override
  String get startMock => 'मॉक टेस्ट शुरू करें';

  @override
  String get quickPractice => 'त्वरित अभ्यास';

  @override
  String get continueAttempt => 'अपना टेस्ट जारी रखें';

  @override
  String get recentResults => 'हाल के परिणाम';

  @override
  String get noResultsYet => 'अभी कोई पूरा टेस्ट नहीं।';

  @override
  String get noVerifiedContent =>
      'इस परीक्षा के लिए अभी कोई सत्यापित सामग्री उपलब्ध नहीं है।';

  @override
  String get insufficientPool =>
      'पूरा प्रश्नपत्र बनाने के लिए अभी पर्याप्त सत्यापित प्रश्न नहीं हैं।';

  @override
  String sectionShortfall(String section, int available, int required) {
    return '$section: $required में से $available उपलब्ध';
  }

  @override
  String get activeAttemptExists => 'आपका एक मॉक टेस्ट पहले से चल रहा है।';

  @override
  String get mockInstructionsTitle => 'शुरू करने से पहले';

  @override
  String get mockInstructions =>
      'टाइमर सर्वर द्वारा नियंत्रित है और ऐप छोड़ने पर भी चलता रहता है। उत्तर अपने-आप सहेजे जाते हैं। टेस्ट के दौरान ऐप छोड़ना दर्ज होता है। समर्थित डिवाइस पर स्क्रीनशॉट अवरुद्ध रहते हैं।';

  @override
  String get estimateDisclaimer =>
      'केवल अभ्यास अनुमान — आधिकारिक UKSSSC परीक्षा या परिणाम नहीं।';

  @override
  String timeLeft(String time) {
    return 'शेष समय $time';
  }

  @override
  String get untimed => 'समय-सीमा नहीं';

  @override
  String get saved => 'सभी उत्तर सहेजे गए';

  @override
  String get saving => 'सहेजा जा रहा है…';

  @override
  String offlinePending(int count) {
    return '$count उत्तर कनेक्शन की प्रतीक्षा में';
  }

  @override
  String get saveFailed => 'एक उत्तर सहेजा नहीं जा सका';

  @override
  String questionOf(int n, int total) {
    return 'प्रश्न $n / $total';
  }

  @override
  String get previous => 'पिछला';

  @override
  String get saveNext => 'सहेजें और अगला';

  @override
  String get clearResponse => 'मिटाएँ';

  @override
  String get markForReview => 'समीक्षा हेतु चिह्नित करें';

  @override
  String get unmarkReview => 'चिह्न हटाएँ';

  @override
  String get submit => 'जमा करें';

  @override
  String get palette => 'प्रश्न पैलेट';

  @override
  String get stateNotVisited => 'नहीं देखा';

  @override
  String get stateNotAnswered => 'उत्तर नहीं दिया';

  @override
  String get stateAnswered => 'उत्तर दिया';

  @override
  String get stateMarked => 'समीक्षा हेतु चिह्नित';

  @override
  String get stateAnsweredMarked => 'उत्तर दिया व चिह्नित';

  @override
  String get submitConfirmTitle => 'टेस्ट जमा करें?';

  @override
  String submitSummary(int answered, int unanswered, int marked) {
    return 'उत्तर दिए $answered · अनुत्तरित $unanswered · चिह्नित $marked';
  }

  @override
  String unsavedWarning(int count) {
    return '$count उत्तर अभी सहेजे नहीं गए। अभी जमा करने पर केवल सर्वर तक पहुँचे उत्तरों का मूल्यांकन होगा।';
  }

  @override
  String get submitting => 'जमा किया जा रहा है…';

  @override
  String get leaveExamTitle => 'टेस्ट छोड़ें?';

  @override
  String get leaveExamBody =>
      'टाइमर सर्वर पर चलता रहेगा। आप होम से फिर शुरू कर सकते हैं।';

  @override
  String get leave => 'छोड़ें';

  @override
  String get stay => 'रुकें';

  @override
  String integrityWarning(int count) {
    return 'आपने टेस्ट स्क्रीन छोड़ी ($count)। यह दर्ज किया गया है।';
  }

  @override
  String integrityWarningLimit(int count, int limit) {
    return 'आपने टेस्ट स्क्रीन छोड़ी ($limit में से $count)। $limit होने पर टेस्ट स्वतः जमा हो जाएगा।';
  }

  @override
  String get multiWindowWarning =>
      'स्प्लिट-स्क्रीन पाई गई। टेस्ट के दौरान ऐप पूर्ण स्क्रीन में उपयोग करें।';

  @override
  String get checkAnswer => 'उत्तर जाँचें';

  @override
  String correctAnswerIs(String option) {
    return 'सही उत्तर: $option';
  }

  @override
  String get youAreCorrect => 'सही';

  @override
  String get youAreWrong => 'गलत';

  @override
  String get explanation => 'व्याख्या';

  @override
  String get resultTitle => 'परिणाम';

  @override
  String score(String score, String max) {
    return 'अंक $score / $max';
  }

  @override
  String get correctCount => 'सही';

  @override
  String get wrongCount => 'गलत';

  @override
  String get unansweredCount => 'अनुत्तरित';

  @override
  String get negativeMarks => 'ऋणात्मक अंक';

  @override
  String get sectionBreakdown => 'खंडवार विवरण';

  @override
  String get topicBreakdown => 'विषयवार विवरण';

  @override
  String get reviewAnswers => 'उत्तरों की समीक्षा';

  @override
  String get reviewNotReleased =>
      'अंतिम उत्तर कुंजी जारी होने के बाद उत्तर समीक्षा उपलब्ध होगी।';

  @override
  String get timeExpiredSubmitted => 'समय समाप्त — स्वतः जमा किया गया।';

  @override
  String get policySubmitted =>
      'टेस्ट की निष्ठा नीति के अंतर्गत स्वतः जमा। आप सहायता के माध्यम से अपील कर सकते हैं।';

  @override
  String get yourAnswer => 'आपका उत्तर';

  @override
  String get notAnswered => 'उत्तर नहीं दिया';

  @override
  String source(String source) {
    return 'स्रोत: $source';
  }

  @override
  String get reportQuestion => 'समस्या बताएँ';

  @override
  String get reportCategory => 'क्या गलत है?';

  @override
  String get reportWrongAnswer => 'उत्तर गलत लगता है';

  @override
  String get reportAmbiguous => 'अस्पष्ट शब्द';

  @override
  String get reportSourceMismatch => 'स्रोत मेल नहीं खाता';

  @override
  String get reportOutdated => 'पुराना तथ्य';

  @override
  String get reportTypo => 'वर्तनी त्रुटि';

  @override
  String get reportOther => 'अन्य';

  @override
  String get reportComment => 'विवरण (वैकल्पिक)';

  @override
  String get reportEvidence => 'प्रमाण लिंक (वैकल्पिक, https)';

  @override
  String get reportSent =>
      'धन्यवाद। समीक्षक इसकी जाँच करेंगे; सामग्री स्वतः नहीं बदलती।';

  @override
  String get send => 'भेजें';

  @override
  String get practiceSetup => 'अभ्यास सेट करें';

  @override
  String get section => 'खंड';

  @override
  String get allSections => 'सभी खंड';

  @override
  String get topic => 'विषय';

  @override
  String get allTopics => 'सभी विषय';

  @override
  String get numberOfQuestions => 'प्रश्नों की संख्या';

  @override
  String get pyqOnly => 'केवल विगत वर्षों के प्रश्न (सत्यापित)';

  @override
  String get startPractice => 'अभ्यास शुरू करें';

  @override
  String practicePoolSmall(int served, int requested) {
    return 'केवल $served सत्यापित प्रश्न मिले (आपने $requested माँगे)।';
  }

  @override
  String get repeatsNotice =>
      'इस प्रश्नपत्र के कुछ प्रश्न पहले देखे जा चुके हैं: सत्यापित प्रश्न-संग्रह छोटा है।';

  @override
  String get syntheticBanner =>
      'कृत्रिम परीक्षण सामग्री — वास्तविक परीक्षा सामग्री नहीं';

  @override
  String get noNotes => 'आपकी परीक्षाओं के लिए अभी कोई प्रकाशित नोट नहीं।';

  @override
  String get bookmark => 'बुकमार्क';

  @override
  String get removeBookmark => 'बुकमार्क हटाएँ';

  @override
  String get saveOffline => 'ऑफ़लाइन सहेजें';

  @override
  String get removeOffline => 'ऑफ़लाइन प्रति हटाएँ';

  @override
  String get offlineCopy => 'ऑफ़लाइन प्रति';

  @override
  String lastSynced(String time) {
    return 'अंतिम सिंक $time';
  }

  @override
  String get neverSynced => 'अभी सिंक नहीं हुआ';

  @override
  String get syncNow => 'ऑफ़लाइन नोट्स सिंक करें';

  @override
  String noteRetracted(String title, String reason) {
    return '“$title” वापस लिया गया: $reason';
  }

  @override
  String noteUnavailable(String title) {
    return '“$title” अब उपलब्ध नहीं है।';
  }

  @override
  String noteMeta(int version, String date) {
    return 'संस्करण $version · समीक्षा $date';
  }

  @override
  String get offlineNotes => 'ऑफ़लाइन नोट्स';

  @override
  String get bookmarked => 'बुकमार्क किए गए';

  @override
  String get allNotes => 'सभी नोट्स';

  @override
  String get perfEmpty =>
      'अभी कोई पूरा मॉक टेस्ट नहीं। अपनी प्रगति देखने के लिए एक मॉक टेस्ट पूरा करें।';

  @override
  String get perfPracticeEmpty => 'अभी कोई अभ्यास सेट पूरा नहीं।';

  @override
  String get mockTests => 'मॉक टेस्ट';

  @override
  String get practiceSets => 'अभ्यास';

  @override
  String get attempts => 'प्रयास';

  @override
  String get accuracy => 'सटीकता';

  @override
  String get notApplicable => 'लागू नहीं';

  @override
  String get avgTime => 'प्रति उत्तरित प्रश्न औसत समय';

  @override
  String get timeCaveat => 'इसमें ऐप के पृष्ठभूमि में रहने का समय भी शामिल है।';

  @override
  String get scoreTrend => 'अंक प्रवृत्ति (अंतिम 10)';

  @override
  String get lowSample => 'कम प्रश्न — निष्कर्ष नहीं';

  @override
  String get topicAccuracy => 'विषयवार सटीकता';

  @override
  String get history => 'प्रयास इतिहास';

  @override
  String get profileTitle => 'आपकी प्रोफ़ाइल';

  @override
  String get displayName => 'नाम';

  @override
  String get district => 'ज़िला (वैकल्पिक)';

  @override
  String get language => 'पसंदीदा भाषा';

  @override
  String get myExams => 'मेरी परीक्षाएँ';

  @override
  String get editExams => 'परीक्षाएँ बदलें';

  @override
  String get exportData => 'मेरा डेटा निर्यात करें';

  @override
  String get exportReady => 'आपका डेटा निर्यात (JSON):';

  @override
  String get deleteAccount => 'खाता हटाएँ';

  @override
  String get deleteConfirm =>
      'इससे आपकी प्रोफ़ाइल, प्रयास और बुकमार्क स्थायी रूप से हट जाएँगे। जारी रखें?';

  @override
  String get delete => 'हटाएँ';

  @override
  String get profileSaved => 'प्रोफ़ाइल सहेजी गई';

  @override
  String get configError => 'ऐप कॉन्फ़िगर नहीं है';

  @override
  String get practiceMode => 'अभ्यास';

  @override
  String get mockMode => 'मॉक टेस्ट';

  @override
  String get viewResult => 'परिणाम देखें';

  @override
  String get inProgress => 'जारी';

  @override
  String get loading => 'लोड हो रहा है…';

  @override
  String get secureScreenNote =>
      'समर्थित डिवाइस पर टेस्ट के दौरान स्क्रीन कैप्चर अवरुद्ध है। यह हर कैप्चर तरीके को नहीं रोक सकता।';

  @override
  String get continueWithGoogle => 'Google से जारी रखें';

  @override
  String get useEmailInstead => 'इसके बजाय ईमेल कोड से';

  @override
  String get googleHint =>
      'नए हैं? Google से साइन-इन करते ही आपका खाता बन जाएगा।';

  @override
  String get googleFailed =>
      'Google साइन-इन शुरू नहीं हो सका। कनेक्शन जाँचकर पुनः प्रयास करें।';

  @override
  String get aiPracticeLabel => 'AI अभ्यास प्रश्न (आधिकारिक प्रश्न नहीं)';
}
