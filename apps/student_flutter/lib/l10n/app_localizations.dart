import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_hi.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('hi'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'UKSSSC Prep (unofficial)'**
  String get appTitle;

  /// No description provided for @unofficialNotice.
  ///
  /// In en, this message translates to:
  /// **'Independent practice app. Not affiliated with or endorsed by UKSSSC.'**
  String get unofficialNotice;

  /// No description provided for @welcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Prepare with verified material'**
  String get welcomeTitle;

  /// No description provided for @welcomeBody.
  ///
  /// In en, this message translates to:
  /// **'Mock tests and notes for the specific recruitment you are targeting. Content is shown only after source verification.'**
  String get welcomeBody;

  /// No description provided for @getStarted.
  ///
  /// In en, this message translates to:
  /// **'Get started'**
  String get getStarted;

  /// No description provided for @emailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email address'**
  String get emailLabel;

  /// No description provided for @sendCode.
  ///
  /// In en, this message translates to:
  /// **'Email me a sign-in link'**
  String get sendCode;

  /// No description provided for @codeLabel.
  ///
  /// In en, this message translates to:
  /// **'Code from email (only if the email shows one)'**
  String get codeLabel;

  /// No description provided for @verify.
  ///
  /// In en, this message translates to:
  /// **'Verify and continue'**
  String get verify;

  /// No description provided for @codeSent.
  ///
  /// In en, this message translates to:
  /// **'Check your email on this phone and tap the sign-in link. The app will open and sign you in. (If the email has a code instead, enter it below.)'**
  String get codeSent;

  /// No description provided for @signInFailed.
  ///
  /// In en, this message translates to:
  /// **'Sign-in failed. Check the code and try again.'**
  String get signInFailed;

  /// No description provided for @consentText.
  ///
  /// In en, this message translates to:
  /// **'I have read the privacy notice. Only my name, optional district, stream choices and test activity are stored.'**
  String get consentText;

  /// No description provided for @privacyNotice.
  ///
  /// In en, this message translates to:
  /// **'Privacy notice'**
  String get privacyNotice;

  /// No description provided for @signOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOut;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @errorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong.'**
  String get errorGeneric;

  /// No description provided for @networkError.
  ///
  /// In en, this message translates to:
  /// **'No connection. Check your internet and retry.'**
  String get networkError;

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @navPractice.
  ///
  /// In en, this message translates to:
  /// **'Practice'**
  String get navPractice;

  /// No description provided for @navNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get navNotes;

  /// No description provided for @navPerformance.
  ///
  /// In en, this message translates to:
  /// **'Performance'**
  String get navPerformance;

  /// No description provided for @navProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get navProfile;

  /// No description provided for @selectStreams.
  ///
  /// In en, this message translates to:
  /// **'Choose your target exams'**
  String get selectStreams;

  /// No description provided for @searchStreams.
  ///
  /// In en, this message translates to:
  /// **'Search recruitment or post'**
  String get searchStreams;

  /// No description provided for @noStreams.
  ///
  /// In en, this message translates to:
  /// **'No published exam streams yet. Streams appear after their official notification is verified.'**
  String get noStreams;

  /// No description provided for @patternVerified.
  ///
  /// In en, this message translates to:
  /// **'Pattern verified from notification'**
  String get patternVerified;

  /// No description provided for @patternAwaiting.
  ///
  /// In en, this message translates to:
  /// **'Pattern awaiting verification'**
  String get patternAwaiting;

  /// No description provided for @notificationRef.
  ///
  /// In en, this message translates to:
  /// **'Notification: {ref}'**
  String notificationRef(String ref);

  /// No description provided for @notSpecified.
  ///
  /// In en, this message translates to:
  /// **'not specified'**
  String get notSpecified;

  /// No description provided for @noStreamSelected.
  ///
  /// In en, this message translates to:
  /// **'Select at least one exam to begin.'**
  String get noStreamSelected;

  /// No description provided for @startMock.
  ///
  /// In en, this message translates to:
  /// **'Start mock test'**
  String get startMock;

  /// No description provided for @quickPractice.
  ///
  /// In en, this message translates to:
  /// **'Quick practice'**
  String get quickPractice;

  /// No description provided for @continueAttempt.
  ///
  /// In en, this message translates to:
  /// **'Continue your test'**
  String get continueAttempt;

  /// No description provided for @recentResults.
  ///
  /// In en, this message translates to:
  /// **'Recent results'**
  String get recentResults;

  /// No description provided for @noResultsYet.
  ///
  /// In en, this message translates to:
  /// **'No finished tests yet.'**
  String get noResultsYet;

  /// No description provided for @noVerifiedContent.
  ///
  /// In en, this message translates to:
  /// **'No verified content available for this exam yet.'**
  String get noVerifiedContent;

  /// No description provided for @insufficientPool.
  ///
  /// In en, this message translates to:
  /// **'Not enough verified questions to build a full paper yet.'**
  String get insufficientPool;

  /// No description provided for @sectionShortfall.
  ///
  /// In en, this message translates to:
  /// **'{section}: {available} of {required} needed'**
  String sectionShortfall(String section, int available, int required);

  /// No description provided for @activeAttemptExists.
  ///
  /// In en, this message translates to:
  /// **'You already have a mock test in progress.'**
  String get activeAttemptExists;

  /// No description provided for @mockInstructionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Before you start'**
  String get mockInstructionsTitle;

  /// No description provided for @mockInstructions.
  ///
  /// In en, this message translates to:
  /// **'The timer is controlled by the server and keeps running if you leave the app. Answers save automatically. Leaving the app during the test is recorded. Screenshots are blocked on supported devices.'**
  String get mockInstructions;

  /// No description provided for @estimateDisclaimer.
  ///
  /// In en, this message translates to:
  /// **'Practice estimate only — not an official UKSSSC exam or result.'**
  String get estimateDisclaimer;

  /// No description provided for @timeLeft.
  ///
  /// In en, this message translates to:
  /// **'Time left {time}'**
  String timeLeft(String time);

  /// No description provided for @untimed.
  ///
  /// In en, this message translates to:
  /// **'Untimed'**
  String get untimed;

  /// No description provided for @saved.
  ///
  /// In en, this message translates to:
  /// **'All answers saved'**
  String get saved;

  /// No description provided for @saving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get saving;

  /// No description provided for @offlinePending.
  ///
  /// In en, this message translates to:
  /// **'{count} answers waiting for connection'**
  String offlinePending(int count);

  /// No description provided for @saveFailed.
  ///
  /// In en, this message translates to:
  /// **'An answer could not be saved'**
  String get saveFailed;

  /// No description provided for @questionOf.
  ///
  /// In en, this message translates to:
  /// **'Question {n} of {total}'**
  String questionOf(int n, int total);

  /// No description provided for @previous.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get previous;

  /// No description provided for @saveNext.
  ///
  /// In en, this message translates to:
  /// **'Save & next'**
  String get saveNext;

  /// No description provided for @clearResponse.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearResponse;

  /// No description provided for @markForReview.
  ///
  /// In en, this message translates to:
  /// **'Mark for review'**
  String get markForReview;

  /// No description provided for @unmarkReview.
  ///
  /// In en, this message translates to:
  /// **'Unmark'**
  String get unmarkReview;

  /// No description provided for @submit.
  ///
  /// In en, this message translates to:
  /// **'Submit'**
  String get submit;

  /// No description provided for @palette.
  ///
  /// In en, this message translates to:
  /// **'Question palette'**
  String get palette;

  /// No description provided for @stateNotVisited.
  ///
  /// In en, this message translates to:
  /// **'Not visited'**
  String get stateNotVisited;

  /// No description provided for @stateNotAnswered.
  ///
  /// In en, this message translates to:
  /// **'Not answered'**
  String get stateNotAnswered;

  /// No description provided for @stateAnswered.
  ///
  /// In en, this message translates to:
  /// **'Answered'**
  String get stateAnswered;

  /// No description provided for @stateMarked.
  ///
  /// In en, this message translates to:
  /// **'Marked for review'**
  String get stateMarked;

  /// No description provided for @stateAnsweredMarked.
  ///
  /// In en, this message translates to:
  /// **'Answered & marked'**
  String get stateAnsweredMarked;

  /// No description provided for @submitConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Submit test?'**
  String get submitConfirmTitle;

  /// No description provided for @submitSummary.
  ///
  /// In en, this message translates to:
  /// **'Answered {answered} · Unanswered {unanswered} · Marked {marked}'**
  String submitSummary(int answered, int unanswered, int marked);

  /// No description provided for @unsavedWarning.
  ///
  /// In en, this message translates to:
  /// **'{count} answers are not saved yet. Submitting now scores only what the server has received.'**
  String unsavedWarning(int count);

  /// No description provided for @submitting.
  ///
  /// In en, this message translates to:
  /// **'Submitting…'**
  String get submitting;

  /// No description provided for @leaveExamTitle.
  ///
  /// In en, this message translates to:
  /// **'Leave the test?'**
  String get leaveExamTitle;

  /// No description provided for @leaveExamBody.
  ///
  /// In en, this message translates to:
  /// **'The timer keeps running on the server. You can resume from Home.'**
  String get leaveExamBody;

  /// No description provided for @leave.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get leave;

  /// No description provided for @stay.
  ///
  /// In en, this message translates to:
  /// **'Stay'**
  String get stay;

  /// No description provided for @integrityWarning.
  ///
  /// In en, this message translates to:
  /// **'You left the test screen ({count}). This is recorded.'**
  String integrityWarning(int count);

  /// No description provided for @integrityWarningLimit.
  ///
  /// In en, this message translates to:
  /// **'You left the test screen ({count} of {limit}). At {limit} the test is submitted automatically.'**
  String integrityWarningLimit(int count, int limit);

  /// No description provided for @multiWindowWarning.
  ///
  /// In en, this message translates to:
  /// **'Split-screen detected. Please use the app in full screen during the test.'**
  String get multiWindowWarning;

  /// No description provided for @checkAnswer.
  ///
  /// In en, this message translates to:
  /// **'Check answer'**
  String get checkAnswer;

  /// No description provided for @correctAnswerIs.
  ///
  /// In en, this message translates to:
  /// **'Correct answer: {option}'**
  String correctAnswerIs(String option);

  /// No description provided for @youAreCorrect.
  ///
  /// In en, this message translates to:
  /// **'Correct'**
  String get youAreCorrect;

  /// No description provided for @youAreWrong.
  ///
  /// In en, this message translates to:
  /// **'Incorrect'**
  String get youAreWrong;

  /// No description provided for @explanation.
  ///
  /// In en, this message translates to:
  /// **'Explanation'**
  String get explanation;

  /// No description provided for @resultTitle.
  ///
  /// In en, this message translates to:
  /// **'Result'**
  String get resultTitle;

  /// No description provided for @score.
  ///
  /// In en, this message translates to:
  /// **'Score {score} / {max}'**
  String score(String score, String max);

  /// No description provided for @correctCount.
  ///
  /// In en, this message translates to:
  /// **'Correct'**
  String get correctCount;

  /// No description provided for @wrongCount.
  ///
  /// In en, this message translates to:
  /// **'Wrong'**
  String get wrongCount;

  /// No description provided for @unansweredCount.
  ///
  /// In en, this message translates to:
  /// **'Unanswered'**
  String get unansweredCount;

  /// No description provided for @negativeMarks.
  ///
  /// In en, this message translates to:
  /// **'Negative marks'**
  String get negativeMarks;

  /// No description provided for @sectionBreakdown.
  ///
  /// In en, this message translates to:
  /// **'Section breakdown'**
  String get sectionBreakdown;

  /// No description provided for @topicBreakdown.
  ///
  /// In en, this message translates to:
  /// **'Topic breakdown'**
  String get topicBreakdown;

  /// No description provided for @reviewAnswers.
  ///
  /// In en, this message translates to:
  /// **'Review answers'**
  String get reviewAnswers;

  /// No description provided for @reviewNotReleased.
  ///
  /// In en, this message translates to:
  /// **'Answer review will be available after the administrator releases the final key.'**
  String get reviewNotReleased;

  /// No description provided for @timeExpiredSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Time ended — submitted automatically.'**
  String get timeExpiredSubmitted;

  /// No description provided for @policySubmitted.
  ///
  /// In en, this message translates to:
  /// **'Submitted automatically under the test\'s integrity policy. You may appeal through support.'**
  String get policySubmitted;

  /// No description provided for @yourAnswer.
  ///
  /// In en, this message translates to:
  /// **'Your answer'**
  String get yourAnswer;

  /// No description provided for @notAnswered.
  ///
  /// In en, this message translates to:
  /// **'Not answered'**
  String get notAnswered;

  /// No description provided for @source.
  ///
  /// In en, this message translates to:
  /// **'Source: {source}'**
  String source(String source);

  /// No description provided for @reportQuestion.
  ///
  /// In en, this message translates to:
  /// **'Report a problem'**
  String get reportQuestion;

  /// No description provided for @reportCategory.
  ///
  /// In en, this message translates to:
  /// **'What is wrong?'**
  String get reportCategory;

  /// No description provided for @reportWrongAnswer.
  ///
  /// In en, this message translates to:
  /// **'Answer seems wrong'**
  String get reportWrongAnswer;

  /// No description provided for @reportAmbiguous.
  ///
  /// In en, this message translates to:
  /// **'Ambiguous wording'**
  String get reportAmbiguous;

  /// No description provided for @reportSourceMismatch.
  ///
  /// In en, this message translates to:
  /// **'Source mismatch'**
  String get reportSourceMismatch;

  /// No description provided for @reportOutdated.
  ///
  /// In en, this message translates to:
  /// **'Outdated fact'**
  String get reportOutdated;

  /// No description provided for @reportTypo.
  ///
  /// In en, this message translates to:
  /// **'Typo'**
  String get reportTypo;

  /// No description provided for @reportOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get reportOther;

  /// No description provided for @reportComment.
  ///
  /// In en, this message translates to:
  /// **'Details (optional)'**
  String get reportComment;

  /// No description provided for @reportEvidence.
  ///
  /// In en, this message translates to:
  /// **'Evidence link (optional, https)'**
  String get reportEvidence;

  /// No description provided for @reportSent.
  ///
  /// In en, this message translates to:
  /// **'Thank you. A reviewer will check it; live content is not changed automatically.'**
  String get reportSent;

  /// No description provided for @send.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get send;

  /// No description provided for @practiceSetup.
  ///
  /// In en, this message translates to:
  /// **'Set up practice'**
  String get practiceSetup;

  /// No description provided for @section.
  ///
  /// In en, this message translates to:
  /// **'Section'**
  String get section;

  /// No description provided for @allSections.
  ///
  /// In en, this message translates to:
  /// **'All sections'**
  String get allSections;

  /// No description provided for @topic.
  ///
  /// In en, this message translates to:
  /// **'Topic'**
  String get topic;

  /// No description provided for @allTopics.
  ///
  /// In en, this message translates to:
  /// **'All topics'**
  String get allTopics;

  /// No description provided for @numberOfQuestions.
  ///
  /// In en, this message translates to:
  /// **'Number of questions'**
  String get numberOfQuestions;

  /// No description provided for @pyqOnly.
  ///
  /// In en, this message translates to:
  /// **'Previous-year questions only (verified)'**
  String get pyqOnly;

  /// No description provided for @startPractice.
  ///
  /// In en, this message translates to:
  /// **'Start practice'**
  String get startPractice;

  /// No description provided for @practicePoolSmall.
  ///
  /// In en, this message translates to:
  /// **'Only {served} verified questions matched (you asked for {requested}).'**
  String practicePoolSmall(int served, int requested);

  /// No description provided for @repeatsNotice.
  ///
  /// In en, this message translates to:
  /// **'Some questions in this paper were seen before: the verified pool is small.'**
  String get repeatsNotice;

  /// No description provided for @syntheticBanner.
  ///
  /// In en, this message translates to:
  /// **'SYNTHETIC TEST CONTENT — not real exam material'**
  String get syntheticBanner;

  /// No description provided for @noNotes.
  ///
  /// In en, this message translates to:
  /// **'No published notes for your exams yet.'**
  String get noNotes;

  /// No description provided for @bookmark.
  ///
  /// In en, this message translates to:
  /// **'Bookmark'**
  String get bookmark;

  /// No description provided for @removeBookmark.
  ///
  /// In en, this message translates to:
  /// **'Remove bookmark'**
  String get removeBookmark;

  /// No description provided for @saveOffline.
  ///
  /// In en, this message translates to:
  /// **'Save for offline'**
  String get saveOffline;

  /// No description provided for @removeOffline.
  ///
  /// In en, this message translates to:
  /// **'Remove offline copy'**
  String get removeOffline;

  /// No description provided for @offlineCopy.
  ///
  /// In en, this message translates to:
  /// **'Offline copy'**
  String get offlineCopy;

  /// No description provided for @lastSynced.
  ///
  /// In en, this message translates to:
  /// **'Last synced {time}'**
  String lastSynced(String time);

  /// No description provided for @neverSynced.
  ///
  /// In en, this message translates to:
  /// **'Not synced yet'**
  String get neverSynced;

  /// No description provided for @syncNow.
  ///
  /// In en, this message translates to:
  /// **'Sync offline notes'**
  String get syncNow;

  /// No description provided for @noteRetracted.
  ///
  /// In en, this message translates to:
  /// **'“{title}” was retracted: {reason}'**
  String noteRetracted(String title, String reason);

  /// No description provided for @noteUnavailable.
  ///
  /// In en, this message translates to:
  /// **'“{title}” is no longer available.'**
  String noteUnavailable(String title);

  /// No description provided for @noteMeta.
  ///
  /// In en, this message translates to:
  /// **'Version {version} · reviewed {date}'**
  String noteMeta(int version, String date);

  /// No description provided for @offlineNotes.
  ///
  /// In en, this message translates to:
  /// **'Offline notes'**
  String get offlineNotes;

  /// No description provided for @bookmarked.
  ///
  /// In en, this message translates to:
  /// **'Bookmarked'**
  String get bookmarked;

  /// No description provided for @allNotes.
  ///
  /// In en, this message translates to:
  /// **'All notes'**
  String get allNotes;

  /// No description provided for @perfEmpty.
  ///
  /// In en, this message translates to:
  /// **'No finished mock tests yet. Complete a mock test to see your trend here.'**
  String get perfEmpty;

  /// No description provided for @perfPracticeEmpty.
  ///
  /// In en, this message translates to:
  /// **'No finished practice sets yet.'**
  String get perfPracticeEmpty;

  /// No description provided for @mockTests.
  ///
  /// In en, this message translates to:
  /// **'Mock tests'**
  String get mockTests;

  /// No description provided for @practiceSets.
  ///
  /// In en, this message translates to:
  /// **'Practice'**
  String get practiceSets;

  /// No description provided for @attempts.
  ///
  /// In en, this message translates to:
  /// **'Attempts'**
  String get attempts;

  /// No description provided for @accuracy.
  ///
  /// In en, this message translates to:
  /// **'Accuracy'**
  String get accuracy;

  /// No description provided for @notApplicable.
  ///
  /// In en, this message translates to:
  /// **'N/A'**
  String get notApplicable;

  /// No description provided for @avgTime.
  ///
  /// In en, this message translates to:
  /// **'Avg. time per answered question'**
  String get avgTime;

  /// No description provided for @timeCaveat.
  ///
  /// In en, this message translates to:
  /// **'Includes time the app was in the background.'**
  String get timeCaveat;

  /// No description provided for @scoreTrend.
  ///
  /// In en, this message translates to:
  /// **'Score trend (last 10)'**
  String get scoreTrend;

  /// No description provided for @lowSample.
  ///
  /// In en, this message translates to:
  /// **'few questions — not conclusive'**
  String get lowSample;

  /// No description provided for @topicAccuracy.
  ///
  /// In en, this message translates to:
  /// **'Topic accuracy'**
  String get topicAccuracy;

  /// No description provided for @history.
  ///
  /// In en, this message translates to:
  /// **'Attempt history'**
  String get history;

  /// No description provided for @profileTitle.
  ///
  /// In en, this message translates to:
  /// **'Your profile'**
  String get profileTitle;

  /// No description provided for @displayName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get displayName;

  /// No description provided for @district.
  ///
  /// In en, this message translates to:
  /// **'District (optional)'**
  String get district;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Preferred language'**
  String get language;

  /// No description provided for @myExams.
  ///
  /// In en, this message translates to:
  /// **'My exams'**
  String get myExams;

  /// No description provided for @editExams.
  ///
  /// In en, this message translates to:
  /// **'Change exams'**
  String get editExams;

  /// No description provided for @exportData.
  ///
  /// In en, this message translates to:
  /// **'Export my data'**
  String get exportData;

  /// No description provided for @exportReady.
  ///
  /// In en, this message translates to:
  /// **'Your data export (JSON):'**
  String get exportReady;

  /// No description provided for @deleteAccount.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get deleteAccount;

  /// No description provided for @deleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'This permanently deletes your profile, attempts and bookmarks. Continue?'**
  String get deleteConfirm;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @profileSaved.
  ///
  /// In en, this message translates to:
  /// **'Profile saved'**
  String get profileSaved;

  /// No description provided for @configError.
  ///
  /// In en, this message translates to:
  /// **'App is not configured'**
  String get configError;

  /// No description provided for @practiceMode.
  ///
  /// In en, this message translates to:
  /// **'Practice'**
  String get practiceMode;

  /// No description provided for @mockMode.
  ///
  /// In en, this message translates to:
  /// **'Mock test'**
  String get mockMode;

  /// No description provided for @viewResult.
  ///
  /// In en, this message translates to:
  /// **'View result'**
  String get viewResult;

  /// No description provided for @inProgress.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get inProgress;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get loading;

  /// No description provided for @secureScreenNote.
  ///
  /// In en, this message translates to:
  /// **'Screen capture is blocked during tests on supported devices. This cannot stop every capture method.'**
  String get secureScreenNote;

  /// No description provided for @continueWithGoogle.
  ///
  /// In en, this message translates to:
  /// **'Continue with Google'**
  String get continueWithGoogle;

  /// No description provided for @useEmailInstead.
  ///
  /// In en, this message translates to:
  /// **'Use email code instead'**
  String get useEmailInstead;

  /// No description provided for @googleHint.
  ///
  /// In en, this message translates to:
  /// **'New here? Signing in with Google creates your account.'**
  String get googleHint;

  /// No description provided for @googleFailed.
  ///
  /// In en, this message translates to:
  /// **'Google sign-in could not be started. Check your connection and try again.'**
  String get googleFailed;

  /// Chip shown on AI-generated practice questions
  ///
  /// In en, this message translates to:
  /// **'AI practice question (not an official question)'**
  String get aiPracticeLabel;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'hi'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'hi':
      return AppLocalizationsHi();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
