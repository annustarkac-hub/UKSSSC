// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'UKSSSC Prep (unofficial)';

  @override
  String get unofficialNotice =>
      'Independent practice app. Not affiliated with or endorsed by UKSSSC.';

  @override
  String get welcomeTitle => 'Prepare with verified material';

  @override
  String get welcomeBody =>
      'Mock tests and notes for the specific recruitment you are targeting. Content is shown only after source verification.';

  @override
  String get getStarted => 'Get started';

  @override
  String get emailLabel => 'Email address';

  @override
  String get sendCode => 'Email me a sign-in link';

  @override
  String get codeLabel => 'Code from email (only if the email shows one)';

  @override
  String get verify => 'Verify and continue';

  @override
  String get codeSent =>
      'Check your email on this phone and tap the sign-in link. The app will open and sign you in. (If the email has a code instead, enter it below.)';

  @override
  String get signInFailed => 'Sign-in failed. Check the code and try again.';

  @override
  String get consentText =>
      'I have read the privacy notice. Only my name, optional district, stream choices and test activity are stored.';

  @override
  String get privacyNotice => 'Privacy notice';

  @override
  String get signOut => 'Sign out';

  @override
  String get retry => 'Retry';

  @override
  String get cancel => 'Cancel';

  @override
  String get save => 'Save';

  @override
  String get close => 'Close';

  @override
  String get errorGeneric => 'Something went wrong.';

  @override
  String get networkError => 'No connection. Check your internet and retry.';

  @override
  String get navHome => 'Home';

  @override
  String get navPractice => 'Practice';

  @override
  String get navNotes => 'Notes';

  @override
  String get navPerformance => 'Performance';

  @override
  String get navProfile => 'Profile';

  @override
  String get selectStreams => 'Choose your target exams';

  @override
  String get searchStreams => 'Search recruitment or post';

  @override
  String get noStreams =>
      'No published exam streams yet. Streams appear after their official notification is verified.';

  @override
  String get patternVerified => 'Pattern verified from notification';

  @override
  String get patternAwaiting => 'Pattern awaiting verification';

  @override
  String notificationRef(String ref) {
    return 'Notification: $ref';
  }

  @override
  String get notSpecified => 'not specified';

  @override
  String get noStreamSelected => 'Select at least one exam to begin.';

  @override
  String get startMock => 'Start mock test';

  @override
  String get quickPractice => 'Quick practice';

  @override
  String get continueAttempt => 'Continue your test';

  @override
  String get recentResults => 'Recent results';

  @override
  String get noResultsYet => 'No finished tests yet.';

  @override
  String get noVerifiedContent =>
      'No verified content available for this exam yet.';

  @override
  String get insufficientPool =>
      'Not enough verified questions to build a full paper yet.';

  @override
  String sectionShortfall(String section, int available, int required) {
    return '$section: $available of $required needed';
  }

  @override
  String get activeAttemptExists => 'You already have a mock test in progress.';

  @override
  String get mockInstructionsTitle => 'Before you start';

  @override
  String get mockInstructions =>
      'The timer is controlled by the server and keeps running if you leave the app. Answers save automatically. Leaving the app during the test is recorded. Screenshots are blocked on supported devices.';

  @override
  String get estimateDisclaimer =>
      'Practice estimate only — not an official UKSSSC exam or result.';

  @override
  String timeLeft(String time) {
    return 'Time left $time';
  }

  @override
  String get untimed => 'Untimed';

  @override
  String get saved => 'All answers saved';

  @override
  String get saving => 'Saving…';

  @override
  String offlinePending(int count) {
    return '$count answers waiting for connection';
  }

  @override
  String get saveFailed => 'An answer could not be saved';

  @override
  String questionOf(int n, int total) {
    return 'Question $n of $total';
  }

  @override
  String get previous => 'Previous';

  @override
  String get saveNext => 'Save & next';

  @override
  String get clearResponse => 'Clear';

  @override
  String get markForReview => 'Mark for review';

  @override
  String get unmarkReview => 'Unmark';

  @override
  String get submit => 'Submit';

  @override
  String get palette => 'Question palette';

  @override
  String get stateNotVisited => 'Not visited';

  @override
  String get stateNotAnswered => 'Not answered';

  @override
  String get stateAnswered => 'Answered';

  @override
  String get stateMarked => 'Marked for review';

  @override
  String get stateAnsweredMarked => 'Answered & marked';

  @override
  String get submitConfirmTitle => 'Submit test?';

  @override
  String submitSummary(int answered, int unanswered, int marked) {
    return 'Answered $answered · Unanswered $unanswered · Marked $marked';
  }

  @override
  String unsavedWarning(int count) {
    return '$count answers are not saved yet. Submitting now scores only what the server has received.';
  }

  @override
  String get submitting => 'Submitting…';

  @override
  String get leaveExamTitle => 'Leave the test?';

  @override
  String get leaveExamBody =>
      'The timer keeps running on the server. You can resume from Home.';

  @override
  String get leave => 'Leave';

  @override
  String get stay => 'Stay';

  @override
  String integrityWarning(int count) {
    return 'You left the test screen ($count). This is recorded.';
  }

  @override
  String integrityWarningLimit(int count, int limit) {
    return 'You left the test screen ($count of $limit). At $limit the test is submitted automatically.';
  }

  @override
  String get multiWindowWarning =>
      'Split-screen detected. Please use the app in full screen during the test.';

  @override
  String get checkAnswer => 'Check answer';

  @override
  String correctAnswerIs(String option) {
    return 'Correct answer: $option';
  }

  @override
  String get youAreCorrect => 'Correct';

  @override
  String get youAreWrong => 'Incorrect';

  @override
  String get explanation => 'Explanation';

  @override
  String get resultTitle => 'Result';

  @override
  String score(String score, String max) {
    return 'Score $score / $max';
  }

  @override
  String get correctCount => 'Correct';

  @override
  String get wrongCount => 'Wrong';

  @override
  String get unansweredCount => 'Unanswered';

  @override
  String get negativeMarks => 'Negative marks';

  @override
  String get sectionBreakdown => 'Section breakdown';

  @override
  String get topicBreakdown => 'Topic breakdown';

  @override
  String get reviewAnswers => 'Review answers';

  @override
  String get reviewNotReleased =>
      'Answer review will be available after the administrator releases the final key.';

  @override
  String get timeExpiredSubmitted => 'Time ended — submitted automatically.';

  @override
  String get policySubmitted =>
      'Submitted automatically under the test\'s integrity policy. You may appeal through support.';

  @override
  String get yourAnswer => 'Your answer';

  @override
  String get notAnswered => 'Not answered';

  @override
  String source(String source) {
    return 'Source: $source';
  }

  @override
  String get reportQuestion => 'Report a problem';

  @override
  String get reportCategory => 'What is wrong?';

  @override
  String get reportWrongAnswer => 'Answer seems wrong';

  @override
  String get reportAmbiguous => 'Ambiguous wording';

  @override
  String get reportSourceMismatch => 'Source mismatch';

  @override
  String get reportOutdated => 'Outdated fact';

  @override
  String get reportTypo => 'Typo';

  @override
  String get reportOther => 'Other';

  @override
  String get reportComment => 'Details (optional)';

  @override
  String get reportEvidence => 'Evidence link (optional, https)';

  @override
  String get reportSent =>
      'Thank you. A reviewer will check it; live content is not changed automatically.';

  @override
  String get send => 'Send';

  @override
  String get practiceSetup => 'Set up practice';

  @override
  String get section => 'Section';

  @override
  String get allSections => 'All sections';

  @override
  String get topic => 'Topic';

  @override
  String get allTopics => 'All topics';

  @override
  String get numberOfQuestions => 'Number of questions';

  @override
  String get pyqOnly => 'Previous-year questions only (verified)';

  @override
  String get startPractice => 'Start practice';

  @override
  String practicePoolSmall(int served, int requested) {
    return 'Only $served verified questions matched (you asked for $requested).';
  }

  @override
  String get repeatsNotice =>
      'Some questions in this paper were seen before: the verified pool is small.';

  @override
  String get syntheticBanner =>
      'SYNTHETIC TEST CONTENT — not real exam material';

  @override
  String get noNotes => 'No published notes for your exams yet.';

  @override
  String get bookmark => 'Bookmark';

  @override
  String get removeBookmark => 'Remove bookmark';

  @override
  String get saveOffline => 'Save for offline';

  @override
  String get removeOffline => 'Remove offline copy';

  @override
  String get offlineCopy => 'Offline copy';

  @override
  String lastSynced(String time) {
    return 'Last synced $time';
  }

  @override
  String get neverSynced => 'Not synced yet';

  @override
  String get syncNow => 'Sync offline notes';

  @override
  String noteRetracted(String title, String reason) {
    return '“$title” was retracted: $reason';
  }

  @override
  String noteUnavailable(String title) {
    return '“$title” is no longer available.';
  }

  @override
  String noteMeta(int version, String date) {
    return 'Version $version · reviewed $date';
  }

  @override
  String get offlineNotes => 'Offline notes';

  @override
  String get bookmarked => 'Bookmarked';

  @override
  String get allNotes => 'All notes';

  @override
  String get perfEmpty =>
      'No finished mock tests yet. Complete a mock test to see your trend here.';

  @override
  String get perfPracticeEmpty => 'No finished practice sets yet.';

  @override
  String get mockTests => 'Mock tests';

  @override
  String get practiceSets => 'Practice';

  @override
  String get attempts => 'Attempts';

  @override
  String get accuracy => 'Accuracy';

  @override
  String get notApplicable => 'N/A';

  @override
  String get avgTime => 'Avg. time per answered question';

  @override
  String get timeCaveat => 'Includes time the app was in the background.';

  @override
  String get scoreTrend => 'Score trend (last 10)';

  @override
  String get lowSample => 'few questions — not conclusive';

  @override
  String get topicAccuracy => 'Topic accuracy';

  @override
  String get history => 'Attempt history';

  @override
  String get profileTitle => 'Your profile';

  @override
  String get displayName => 'Name';

  @override
  String get district => 'District (optional)';

  @override
  String get language => 'Preferred language';

  @override
  String get myExams => 'My exams';

  @override
  String get editExams => 'Change exams';

  @override
  String get exportData => 'Export my data';

  @override
  String get exportReady => 'Your data export (JSON):';

  @override
  String get deleteAccount => 'Delete account';

  @override
  String get deleteConfirm =>
      'This permanently deletes your profile, attempts and bookmarks. Continue?';

  @override
  String get delete => 'Delete';

  @override
  String get profileSaved => 'Profile saved';

  @override
  String get configError => 'App is not configured';

  @override
  String get practiceMode => 'Practice';

  @override
  String get mockMode => 'Mock test';

  @override
  String get viewResult => 'View result';

  @override
  String get inProgress => 'In progress';

  @override
  String get loading => 'Loading…';

  @override
  String get secureScreenNote =>
      'Screen capture is blocked during tests on supported devices. This cannot stop every capture method.';

  @override
  String get continueWithGoogle => 'Continue with Google';

  @override
  String get useEmailInstead => 'Use email code instead';

  @override
  String get googleHint =>
      'New here? Signing in with Google creates your account.';

  @override
  String get googleFailed =>
      'Google sign-in could not be started. Check your connection and try again.';

  @override
  String get aiPracticeLabel =>
      'AI practice question (not an official question)';
}
