import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_bn.dart';
import 'app_localizations_en.dart';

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
  AppLocalizations(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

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
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('bn'),
    Locale('en')
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Pashe Achi'**
  String get appTitle;

  /// No description provided for @home.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get home;

  /// No description provided for @chat.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get chat;

  /// No description provided for @feedback.
  ///
  /// In en, this message translates to:
  /// **'Feedback'**
  String get feedback;

  /// No description provided for @profile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profile;

  /// No description provided for @call999.
  ///
  /// In en, this message translates to:
  /// **'Call 999'**
  String get call999;

  /// No description provided for @imSafe.
  ///
  /// In en, this message translates to:
  /// **'I\'m safe'**
  String get imSafe;

  /// No description provided for @sosSaved.
  ///
  /// In en, this message translates to:
  /// **'SOS saved. Nearby app users and your contacts are being notified. This app does not contact police. Call 999 for emergency services.'**
  String get sosSaved;

  /// No description provided for @sosQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued. Will send when online. Notify contacts by SMS now, or call 999.'**
  String get sosQueued;

  /// No description provided for @hazards.
  ///
  /// In en, this message translates to:
  /// **'Hazards'**
  String get hazards;

  /// No description provided for @resilience.
  ///
  /// In en, this message translates to:
  /// **'Resilience'**
  String get resilience;

  /// No description provided for @waterlogging.
  ///
  /// In en, this message translates to:
  /// **'Waterlogging'**
  String get waterlogging;

  /// No description provided for @safeTimer.
  ///
  /// In en, this message translates to:
  /// **'Safe timer'**
  String get safeTimer;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @insufficientData.
  ///
  /// In en, this message translates to:
  /// **'Insufficient data'**
  String get insufficientData;

  /// No description provided for @login.
  ///
  /// In en, this message translates to:
  /// **'Login'**
  String get login;

  /// No description provided for @signUp.
  ///
  /// In en, this message translates to:
  /// **'Sign Up'**
  String get signUp;

  /// No description provided for @logoutFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to sign out. Try again.'**
  String get logoutFailed;

  /// No description provided for @sosHint.
  ///
  /// In en, this message translates to:
  /// **'Tap SOS to alert nearby app users and your contacts. Call 999 for emergency services.'**
  String get sosHint;

  /// No description provided for @alertMap.
  ///
  /// In en, this message translates to:
  /// **'Alert Map'**
  String get alertMap;

  /// No description provided for @alertMapSub.
  ///
  /// In en, this message translates to:
  /// **'View danger alerts on interactive map.'**
  String get alertMapSub;

  /// No description provided for @unsafeAreas.
  ///
  /// In en, this message translates to:
  /// **'Unsafe Areas'**
  String get unsafeAreas;

  /// No description provided for @unsafeAreasSub.
  ///
  /// In en, this message translates to:
  /// **'Community reports near you.'**
  String get unsafeAreasSub;

  /// No description provided for @routeSuggestions.
  ///
  /// In en, this message translates to:
  /// **'Route suggestions'**
  String get routeSuggestions;

  /// No description provided for @routeSuggestionsSub.
  ///
  /// In en, this message translates to:
  /// **'Compare walks using community reports.'**
  String get routeSuggestionsSub;

  /// No description provided for @safetyNotes.
  ///
  /// In en, this message translates to:
  /// **'Safety notes'**
  String get safetyNotes;

  /// No description provided for @safetyNotesSub.
  ///
  /// In en, this message translates to:
  /// **'Verified guidance stored on this phone.'**
  String get safetyNotesSub;

  /// No description provided for @womenSafety.
  ///
  /// In en, this message translates to:
  /// **'Women safety'**
  String get womenSafety;

  /// No description provided for @womenSafetySub.
  ///
  /// In en, this message translates to:
  /// **'Discreet help and 999 or 109. This cannot stop an offender.'**
  String get womenSafetySub;

  /// No description provided for @nearestHelp.
  ///
  /// In en, this message translates to:
  /// **'Nearest help'**
  String get nearestHelp;

  /// No description provided for @nearestHelpSub.
  ///
  /// In en, this message translates to:
  /// **'Police, hospital, fire station, pharmacy.'**
  String get nearestHelpSub;

  /// No description provided for @scamCheck.
  ///
  /// In en, this message translates to:
  /// **'Scam check'**
  String get scamCheck;

  /// No description provided for @scamCheckSub.
  ///
  /// In en, this message translates to:
  /// **'Check a bKash, Nagad, or job message.'**
  String get scamCheckSub;

  /// No description provided for @hazardsSub.
  ///
  /// In en, this message translates to:
  /// **'Flood, heat, air, storm and community risk tiles.'**
  String get hazardsSub;

  /// No description provided for @weatherQuakes.
  ///
  /// In en, this message translates to:
  /// **'Weather & quakes'**
  String get weatherQuakes;

  /// No description provided for @weatherQuakesSub.
  ///
  /// In en, this message translates to:
  /// **'OpenWeather and USGS alerts near you.'**
  String get weatherQuakesSub;

  /// No description provided for @safeTimerSub.
  ///
  /// In en, this message translates to:
  /// **'Local check-in timer. Opens SOS only if you choose.'**
  String get safeTimerSub;

  /// No description provided for @communityReports.
  ///
  /// In en, this message translates to:
  /// **'Community Reports'**
  String get communityReports;

  /// No description provided for @communityReportsSub.
  ///
  /// In en, this message translates to:
  /// **'Stay updated on safety concerns.'**
  String get communityReportsSub;

  /// No description provided for @emergencyContacts.
  ///
  /// In en, this message translates to:
  /// **'Emergency Contacts'**
  String get emergencyContacts;

  /// No description provided for @emergencyContactsSub.
  ///
  /// In en, this message translates to:
  /// **'Quickly contact authorities and help centers.'**
  String get emergencyContactsSub;

  /// No description provided for @switchToEn.
  ///
  /// In en, this message translates to:
  /// **'EN'**
  String get switchToEn;

  /// No description provided for @switchToBn.
  ///
  /// In en, this message translates to:
  /// **'বাংলা'**
  String get switchToBn;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @ok.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @send.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get send;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @errorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get errorGeneric;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading...'**
  String get loading;

  /// No description provided for @initializing.
  ///
  /// In en, this message translates to:
  /// **'Initializing...'**
  String get initializing;

  /// No description provided for @areYouOk.
  ///
  /// In en, this message translates to:
  /// **'Are you OK?'**
  String get areYouOk;

  /// No description provided for @openSos.
  ///
  /// In en, this message translates to:
  /// **'Open SOS'**
  String get openSos;

  /// No description provided for @imOk.
  ///
  /// In en, this message translates to:
  /// **'I\'m OK'**
  String get imOk;

  /// No description provided for @sosNotSent.
  ///
  /// In en, this message translates to:
  /// **'SOS not sent'**
  String get sosNotSent;

  /// No description provided for @sosQueuedTitle.
  ///
  /// In en, this message translates to:
  /// **'SOS queued'**
  String get sosQueuedTitle;

  /// No description provided for @sendingSos.
  ///
  /// In en, this message translates to:
  /// **'Sending SOS'**
  String get sendingSos;

  /// No description provided for @newMessage.
  ///
  /// In en, this message translates to:
  /// **'New message'**
  String get newMessage;

  /// No description provided for @welcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Stay Safe, Stay Alert'**
  String get welcomeTitle;

  /// No description provided for @welcomeBody.
  ///
  /// In en, this message translates to:
  /// **'Join us in making our city safer. Get instant alerts and help at your fingertips.'**
  String get welcomeBody;

  /// No description provided for @forgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot Password?'**
  String get forgotPassword;

  /// No description provided for @resetPassword.
  ///
  /// In en, this message translates to:
  /// **'Reset Password'**
  String get resetPassword;

  /// No description provided for @email.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get email;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @fullName.
  ///
  /// In en, this message translates to:
  /// **'Full Name'**
  String get fullName;

  /// No description provided for @confirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm Password'**
  String get confirmPassword;

  /// No description provided for @rememberMe.
  ///
  /// In en, this message translates to:
  /// **'Remember me'**
  String get rememberMe;

  /// No description provided for @continueWithGoogle.
  ///
  /// In en, this message translates to:
  /// **'Continue with Google'**
  String get continueWithGoogle;

  /// No description provided for @welcomeBack.
  ///
  /// In en, this message translates to:
  /// **'Welcome Back!'**
  String get welcomeBack;

  /// No description provided for @loginToContinue.
  ///
  /// In en, this message translates to:
  /// **'Login to continue'**
  String get loginToContinue;

  /// No description provided for @createAccount.
  ///
  /// In en, this message translates to:
  /// **'Create Account'**
  String get createAccount;

  /// No description provided for @signUpToStart.
  ///
  /// In en, this message translates to:
  /// **'Sign up to get started'**
  String get signUpToStart;

  /// No description provided for @alreadyHaveAccount.
  ///
  /// In en, this message translates to:
  /// **'Already have an account?'**
  String get alreadyHaveAccount;

  /// No description provided for @dontHaveAccount.
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account?'**
  String get dontHaveAccount;

  /// No description provided for @backToLogin.
  ///
  /// In en, this message translates to:
  /// **'Back to Login'**
  String get backToLogin;

  /// No description provided for @messages.
  ///
  /// In en, this message translates to:
  /// **'Messages'**
  String get messages;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search...'**
  String get search;

  /// No description provided for @noConversations.
  ///
  /// In en, this message translates to:
  /// **'No conversations yet.'**
  String get noConversations;

  /// No description provided for @today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// No description provided for @block.
  ///
  /// In en, this message translates to:
  /// **'Block'**
  String get block;

  /// No description provided for @call.
  ///
  /// In en, this message translates to:
  /// **'Call'**
  String get call;

  /// No description provided for @active.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get active;

  /// No description provided for @people.
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get people;

  /// No description provided for @recents.
  ///
  /// In en, this message translates to:
  /// **'Recents'**
  String get recents;

  /// No description provided for @authErrorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Sign-in failed. Check your details and try again.'**
  String get authErrorGeneric;

  /// No description provided for @passwordResetSent.
  ///
  /// In en, this message translates to:
  /// **'Password Reset Email Sent'**
  String get passwordResetSent;

  /// No description provided for @forgotPasswordBody.
  ///
  /// In en, this message translates to:
  /// **'Enter your email address and we\'ll send you a link to reset your password.'**
  String get forgotPasswordBody;

  /// No description provided for @yourSafeTimerEndedMarkYourselfSafeOrOpenSos.
  ///
  /// In en, this message translates to:
  /// **'Your safe timer ended. Mark yourself safe, or open SOS.'**
  String get yourSafeTimerEndedMarkYourselfSafeOrOpenSos;

  /// No description provided for @cloudinarySetupRequired.
  ///
  /// In en, this message translates to:
  /// **'🔧 Cloudinary Setup Required'**
  String get cloudinarySetupRequired;

  /// No description provided for @yourAppNeedsCloudinaryConfiguredForImageStorageNdonTWorryItS.
  ///
  /// In en, this message translates to:
  /// **'Your app needs Cloudinary configured for image storage.\\nDon\'t worry - it\'s completely FREE!'**
  String get yourAppNeedsCloudinaryConfiguredForImageStorageNdonTWorryItS;

  /// No description provided for @quickSetupSteps.
  ///
  /// In en, this message translates to:
  /// **'📋 Quick Setup Steps:'**
  String get quickSetupSteps;

  /// No description provided for @n5gbStorage25gbBandwidthFreeForever.
  ///
  /// In en, this message translates to:
  /// **'✅ 25GB storage + 25GB bandwidth FREE forever!'**
  String get n5gbStorage25gbBandwidthFreeForever;

  /// No description provided for @yourProfileFromEditProfile.
  ///
  /// In en, this message translates to:
  /// **'Your profile (from Edit Profile)'**
  String get yourProfileFromEditProfile;

  /// No description provided for @reportedBy.
  ///
  /// In en, this message translates to:
  /// **'Reported by:'**
  String get reportedBy;

  /// No description provided for @route.
  ///
  /// In en, this message translates to:
  /// **'Route'**
  String get route;

  /// No description provided for @unableToConnectToReporterChat.
  ///
  /// In en, this message translates to:
  /// **'Unable to connect to reporter chat.'**
  String get unableToConnectToReporterChat;

  /// No description provided for @chatWithReporter.
  ///
  /// In en, this message translates to:
  /// **'Chat with reporter'**
  String get chatWithReporter;

  /// No description provided for @couldNotOpenGoogleMapsRoute.
  ///
  /// In en, this message translates to:
  /// **'Could not open Google Maps route'**
  String get couldNotOpenGoogleMapsRoute;

  /// No description provided for @chatWithVictim.
  ///
  /// In en, this message translates to:
  /// **'Chat with victim'**
  String get chatWithVictim;

  /// No description provided for @currentlyActive.
  ///
  /// In en, this message translates to:
  /// **'Currently Active'**
  String get currentlyActive;

  /// No description provided for @tapAnActiveUserToStartChatting.
  ///
  /// In en, this message translates to:
  /// **'Tap an active user to start chatting.'**
  String get tapAnActiveUserToStartChatting;

  /// No description provided for @unableToOpenChatRightNow.
  ///
  /// In en, this message translates to:
  /// **'Unable to open chat right now.'**
  String get unableToOpenChatRightNow;

  /// No description provided for @connectWithPeople.
  ///
  /// In en, this message translates to:
  /// **'Connect with people'**
  String get connectWithPeople;

  /// No description provided for @couldNotUploadThePhoto.
  ///
  /// In en, this message translates to:
  /// **'Could not upload the photo'**
  String get couldNotUploadThePhoto;

  /// No description provided for @couldNotSendThePhoto.
  ///
  /// In en, this message translates to:
  /// **'Could not send the photo'**
  String get couldNotSendThePhoto;

  /// No description provided for @couldNotSendMessageTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Could not send message. Try again.'**
  String get couldNotSendMessageTryAgain;

  /// No description provided for @thisPersonIsBlocked.
  ///
  /// In en, this message translates to:
  /// **'This person is blocked.'**
  String get thisPersonIsBlocked;

  /// No description provided for @failedToLoadMessages.
  ///
  /// In en, this message translates to:
  /// **'Failed to load messages.'**
  String get failedToLoadMessages;

  /// No description provided for @sayHelloAndStartTheConversation.
  ///
  /// In en, this message translates to:
  /// **'Say hello and start the conversation.'**
  String get sayHelloAndStartTheConversation;

  /// No description provided for @photoUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Photo unavailable'**
  String get photoUnavailable;

  /// No description provided for @donTShareYourAddressOtpOrMoneyDetails.
  ///
  /// In en, this message translates to:
  /// **'Don\'t share your address, OTP, or money details.'**
  String get donTShareYourAddressOtpOrMoneyDetails;

  /// No description provided for @attachPhoto.
  ///
  /// In en, this message translates to:
  /// **'Attach photo'**
  String get attachPhoto;

  /// No description provided for @typeYourMessage.
  ///
  /// In en, this message translates to:
  /// **'Type your message'**
  String get typeYourMessage;

  /// No description provided for @safetyAssistant.
  ///
  /// In en, this message translates to:
  /// **'Safety assistant'**
  String get safetyAssistant;

  /// No description provided for @sos.
  ///
  /// In en, this message translates to:
  /// **'SOS'**
  String get sos;

  /// No description provided for @ifALifeIsAtRiskUseSosOrCall999AnswersUseVerifiedNotesAnOnlin.
  ///
  /// In en, this message translates to:
  /// **'If a life is at risk, use SOS or call 999. Answers use verified notes. An online model is used only when those notes are not enough, and no personal details are sent.'**
  String get ifALifeIsAtRiskUseSosOrCall999AnswersUseVerifiedNotesAnOnlin;

  /// No description provided for @aiGeneratedVerifyWith999.
  ///
  /// In en, this message translates to:
  /// **'AI-generated, verify with 999'**
  String get aiGeneratedVerifyWith999;

  /// No description provided for @askInBanglaOrEnglish.
  ///
  /// In en, this message translates to:
  /// **'Ask in Bangla or English'**
  String get askInBanglaOrEnglish;

  /// No description provided for @thisPhotoMayBeGraphicYouCanStillChooseNotToPostIt.
  ///
  /// In en, this message translates to:
  /// **'This photo may be graphic. You can still choose not to post it.'**
  String get thisPhotoMayBeGraphicYouCanStillChooseNotToPostIt;

  /// No description provided for @selectLocation.
  ///
  /// In en, this message translates to:
  /// **'Select Location'**
  String get selectLocation;

  /// No description provided for @tapOnTheMapToSelectALocation.
  ///
  /// In en, this message translates to:
  /// **'Tap on the map to select a location'**
  String get tapOnTheMapToSelectALocation;

  /// No description provided for @alertCenter.
  ///
  /// In en, this message translates to:
  /// **'Alert Center'**
  String get alertCenter;

  /// No description provided for @alertScore.
  ///
  /// In en, this message translates to:
  /// **'Alert Score'**
  String get alertScore;

  /// No description provided for @setNotification.
  ///
  /// In en, this message translates to:
  /// **'Set notification'**
  String get setNotification;

  /// No description provided for @itHelpsYouDonTForgetToReportEmergencies.
  ///
  /// In en, this message translates to:
  /// **'It helps you don\'t forget to report emergencies'**
  String get itHelpsYouDonTForgetToReportEmergencies;

  /// No description provided for @morning.
  ///
  /// In en, this message translates to:
  /// **'Morning'**
  String get morning;

  /// No description provided for @waterDepth.
  ///
  /// In en, this message translates to:
  /// **'Water depth'**
  String get waterDepth;

  /// No description provided for @stayAwayFromLiveWiresCall999DoNotTouchWaterNearDownedLines.
  ///
  /// In en, this message translates to:
  /// **'Stay away from live wires. Call 999. Do not touch water near downed lines.'**
  String get stayAwayFromLiveWiresCall999DoNotTouchWaterNearDownedLines;

  /// No description provided for @thisLooksLikeAnEmergencyUseSos.
  ///
  /// In en, this message translates to:
  /// **'This looks like an emergency. Use SOS'**
  String get thisLooksLikeAnEmergencyUseSos;

  /// No description provided for @apply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get apply;

  /// No description provided for @dismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get dismiss;

  /// No description provided for @severityLevel.
  ///
  /// In en, this message translates to:
  /// **'Severity Level'**
  String get severityLevel;

  /// No description provided for @low.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get low;

  /// No description provided for @high.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get high;

  /// No description provided for @addPhotoEvidence.
  ///
  /// In en, this message translates to:
  /// **'Add Photo Evidence'**
  String get addPhotoEvidence;

  /// No description provided for @takePhoto.
  ///
  /// In en, this message translates to:
  /// **'Take Photo'**
  String get takePhoto;

  /// No description provided for @postWithoutMyName.
  ///
  /// In en, this message translates to:
  /// **'Post without my name'**
  String get postWithoutMyName;

  /// No description provided for @yourAccountStaysInAPrivateRecordSoAbuseCanBeLimitedOtherPeop.
  ///
  /// In en, this message translates to:
  /// **'Your account stays in a private record so abuse can be limited. Other people see Anonymous.'**
  String get yourAccountStaysInAPrivateRecordSoAbuseCanBeLimitedOtherPeop;

  /// No description provided for @newAlert.
  ///
  /// In en, this message translates to:
  /// **'New Alert'**
  String get newAlert;

  /// No description provided for @errorLoadingAlerts.
  ///
  /// In en, this message translates to:
  /// **'Error loading alerts'**
  String get errorLoadingAlerts;

  /// No description provided for @noDangerAlertsReported.
  ///
  /// In en, this message translates to:
  /// **'No danger alerts reported'**
  String get noDangerAlertsReported;

  /// No description provided for @changeDateOrRangeFromTheTopControls.
  ///
  /// In en, this message translates to:
  /// **'Change date or range from the top controls.'**
  String get changeDateOrRangeFromTheTopControls;

  /// No description provided for @reportSavedForReviewItIsNotPublic.
  ///
  /// In en, this message translates to:
  /// **'Report saved for review. It is not public.'**
  String get reportSavedForReviewItIsNotPublic;

  /// No description provided for @unableToOpenChatTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Unable to open chat. Try again.'**
  String get unableToOpenChatTryAgain;

  /// No description provided for @thisPhotoDoesnTSeemToMatchTheAlertTypeYouCanStillPostIt.
  ///
  /// In en, this message translates to:
  /// **'This photo doesn\'t seem to match the alert type. You can still post it.'**
  String get thisPhotoDoesnTSeemToMatchTheAlertTypeYouCanStillPostIt;

  /// No description provided for @alertType.
  ///
  /// In en, this message translates to:
  /// **'Alert Type'**
  String get alertType;

  /// No description provided for @alertTitle.
  ///
  /// In en, this message translates to:
  /// **'Alert Title'**
  String get alertTitle;

  /// No description provided for @eGRobberyAtMainStreet.
  ///
  /// In en, this message translates to:
  /// **'E.g., Robbery at Main Street'**
  String get eGRobberyAtMainStreet;

  /// No description provided for @description.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get description;

  /// No description provided for @describeWhatHappened.
  ///
  /// In en, this message translates to:
  /// **'Describe what happened...'**
  String get describeWhatHappened;

  /// No description provided for @location.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get location;

  /// No description provided for @yourCurrentLocationWillBeUsed.
  ///
  /// In en, this message translates to:
  /// **'Your current location will be used'**
  String get yourCurrentLocationWillBeUsed;

  /// No description provided for @selectRange.
  ///
  /// In en, this message translates to:
  /// **'Select range'**
  String get selectRange;

  /// No description provided for @reportThisAlert.
  ///
  /// In en, this message translates to:
  /// **'Report this alert'**
  String get reportThisAlert;

  /// No description provided for @locationServicesAreDisabled.
  ///
  /// In en, this message translates to:
  /// **'Location services are disabled'**
  String get locationServicesAreDisabled;

  /// No description provided for @locationPermissionsAreDenied.
  ///
  /// In en, this message translates to:
  /// **'Location permissions are denied'**
  String get locationPermissionsAreDenied;

  /// No description provided for @locationPermissionsArePermanentlyDeniedWeCannotRequestPermis.
  ///
  /// In en, this message translates to:
  /// **'Location permissions are permanently denied, we cannot request permissions.'**
  String get locationPermissionsArePermanentlyDeniedWeCannotRequestPermis;

  /// No description provided for @locationNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Location not available'**
  String get locationNotAvailable;

  /// No description provided for @locationUpdated.
  ///
  /// In en, this message translates to:
  /// **'Location updated'**
  String get locationUpdated;

  /// No description provided for @locationIsRequired.
  ///
  /// In en, this message translates to:
  /// **'Location is required'**
  String get locationIsRequired;

  /// No description provided for @dangerAlertSubmittedSuccessfully.
  ///
  /// In en, this message translates to:
  /// **'Danger alert submitted successfully'**
  String get dangerAlertSubmittedSuccessfully;

  /// No description provided for @setAsPrimaryContact.
  ///
  /// In en, this message translates to:
  /// **'Set as primary contact'**
  String get setAsPrimaryContact;

  /// No description provided for @pickFromPhone.
  ///
  /// In en, this message translates to:
  /// **'Pick from phone'**
  String get pickFromPhone;

  /// No description provided for @smsTemplate.
  ///
  /// In en, this message translates to:
  /// **'SMS Template'**
  String get smsTemplate;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @editSmsTemplate.
  ///
  /// In en, this message translates to:
  /// **'Edit SMS Template'**
  String get editSmsTemplate;

  /// No description provided for @noCustomContactsYetNtapToAddOne.
  ///
  /// In en, this message translates to:
  /// **'No custom contacts yet.\\nTap + to add one.'**
  String get noCustomContactsYetNtapToAddOne;

  /// No description provided for @primary.
  ///
  /// In en, this message translates to:
  /// **'PRIMARY'**
  String get primary;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @setAsPrimary.
  ///
  /// In en, this message translates to:
  /// **'Set as primary'**
  String get setAsPrimary;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get name;

  /// No description provided for @phoneNumber.
  ///
  /// In en, this message translates to:
  /// **'Phone Number'**
  String get phoneNumber;

  /// No description provided for @relationshipTag.
  ///
  /// In en, this message translates to:
  /// **'Relationship Tag'**
  String get relationshipTag;

  /// No description provided for @writeYourEmergencySmsText.
  ///
  /// In en, this message translates to:
  /// **'Write your emergency SMS text'**
  String get writeYourEmergencySmsText;

  /// No description provided for @police.
  ///
  /// In en, this message translates to:
  /// **'Police'**
  String get police;

  /// No description provided for @ambulance.
  ///
  /// In en, this message translates to:
  /// **'Ambulance'**
  String get ambulance;

  /// No description provided for @fire.
  ///
  /// In en, this message translates to:
  /// **'Fire'**
  String get fire;

  /// No description provided for @womenHelpline.
  ///
  /// In en, this message translates to:
  /// **'Women Helpline'**
  String get womenHelpline;

  /// No description provided for @smsTemplate2.
  ///
  /// In en, this message translates to:
  /// **'SMS template'**
  String get smsTemplate2;

  /// No description provided for @contactsPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Contacts permission denied'**
  String get contactsPermissionDenied;

  /// No description provided for @couldNotReadSelectedContact.
  ///
  /// In en, this message translates to:
  /// **'Could not read selected contact'**
  String get couldNotReadSelectedContact;

  /// No description provided for @pleaseFillNameAndPhone.
  ///
  /// In en, this message translates to:
  /// **'Please fill name and phone'**
  String get pleaseFillNameAndPhone;

  /// No description provided for @invalidPhoneNumber.
  ///
  /// In en, this message translates to:
  /// **'Invalid phone number'**
  String get invalidPhoneNumber;

  /// No description provided for @cannotOpenSmsApp.
  ///
  /// In en, this message translates to:
  /// **'Cannot open SMS app'**
  String get cannotOpenSmsApp;

  /// No description provided for @cannotOpenDialer.
  ///
  /// In en, this message translates to:
  /// **'Cannot open dialer'**
  String get cannotOpenDialer;

  /// No description provided for @deleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted'**
  String get deleted;

  /// No description provided for @primaryContactUpdated.
  ///
  /// In en, this message translates to:
  /// **'Primary contact updated'**
  String get primaryContactUpdated;

  /// No description provided for @gps.
  ///
  /// In en, this message translates to:
  /// **'GPS'**
  String get gps;

  /// No description provided for @editWeights.
  ///
  /// In en, this message translates to:
  /// **'Edit weights'**
  String get editWeights;

  /// No description provided for @next12HRainMm.
  ///
  /// In en, this message translates to:
  /// **'Next 12 h rain (mm)'**
  String get next12HRainMm;

  /// No description provided for @floodModeOpenRouteSuggestions.
  ///
  /// In en, this message translates to:
  /// **'Flood mode: open route suggestions'**
  String get floodModeOpenRouteSuggestions;

  /// No description provided for @olderWeatherOnlyScreen.
  ///
  /// In en, this message translates to:
  /// **'Older weather-only screen'**
  String get olderWeatherOnlyScreen;

  /// No description provided for @keptAsAFallback.
  ///
  /// In en, this message translates to:
  /// **'Kept as a fallback.'**
  String get keptAsAFallback;

  /// No description provided for @saveWeights.
  ///
  /// In en, this message translates to:
  /// **'Save weights'**
  String get saveWeights;

  /// No description provided for @weatherAndQuakes.
  ///
  /// In en, this message translates to:
  /// **'Weather and quakes'**
  String get weatherAndQuakes;

  /// No description provided for @couldNotLoadPublicHazardFeeds.
  ///
  /// In en, this message translates to:
  /// **'Could not load public hazard feeds.'**
  String get couldNotLoadPublicHazardFeeds;

  /// No description provided for @noThunderstormStrongWindOrNearbyQuakeInThePublicFeedsRightNo.
  ///
  /// In en, this message translates to:
  /// **'No thunderstorm, strong wind, or nearby quake in the public feeds right now.'**
  String get noThunderstormStrongWindOrNearbyQuakeInThePublicFeedsRightNo;

  /// No description provided for @dangerAlertMap.
  ///
  /// In en, this message translates to:
  /// **'Danger Alert Map'**
  String get dangerAlertMap;

  /// No description provided for @gettingYourLocationInBackground.
  ///
  /// In en, this message translates to:
  /// **'Getting your location in background...'**
  String get gettingYourLocationInBackground;

  /// No description provided for @showOnlyUnresolved.
  ///
  /// In en, this message translates to:
  /// **'Show only unresolved'**
  String get showOnlyUnresolved;

  /// No description provided for @minSeverity.
  ///
  /// In en, this message translates to:
  /// **'Min severity'**
  String get minSeverity;

  /// No description provided for @time.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get time;

  /// No description provided for @n4h.
  ///
  /// In en, this message translates to:
  /// **'24h'**
  String get n4h;

  /// No description provided for @nd.
  ///
  /// In en, this message translates to:
  /// **'7d'**
  String get nd;

  /// No description provided for @n0d.
  ///
  /// In en, this message translates to:
  /// **'30d'**
  String get n0d;

  /// No description provided for @all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get all;

  /// No description provided for @legend.
  ///
  /// In en, this message translates to:
  /// **'Legend'**
  String get legend;

  /// No description provided for @centerOnMyLocation.
  ///
  /// In en, this message translates to:
  /// **'Center on my location'**
  String get centerOnMyLocation;

  /// No description provided for @filters.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get filters;

  /// No description provided for @locationPermissionsArePermanentlyDenied.
  ///
  /// In en, this message translates to:
  /// **'Location permissions are permanently denied'**
  String get locationPermissionsArePermanentlyDenied;

  /// No description provided for @centeredOnYourLocation.
  ///
  /// In en, this message translates to:
  /// **'Centered on your location'**
  String get centeredOnYourLocation;

  /// No description provided for @findingYourLocation.
  ///
  /// In en, this message translates to:
  /// **'Finding your location...'**
  String get findingYourLocation;

  /// No description provided for @unableToCenterMapRightNow.
  ///
  /// In en, this message translates to:
  /// **'Unable to center map right now'**
  String get unableToCenterMapRightNow;

  /// No description provided for @followMyLocationEnabled.
  ///
  /// In en, this message translates to:
  /// **'Follow my location enabled'**
  String get followMyLocationEnabled;

  /// No description provided for @followMyLocationDisabled.
  ///
  /// In en, this message translates to:
  /// **'Follow my location disabled'**
  String get followMyLocationDisabled;

  /// No description provided for @noPlaceFoundNearbyCall999.
  ///
  /// In en, this message translates to:
  /// **'No place found nearby. Call 999.'**
  String get noPlaceFoundNearbyCall999;

  /// No description provided for @couldNotLookUpPlacesCall999.
  ///
  /// In en, this message translates to:
  /// **'Could not look up places. Call 999.'**
  String get couldNotLookUpPlacesCall999;

  /// No description provided for @notifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notifications;

  /// No description provided for @signInToSeeNotifications.
  ///
  /// In en, this message translates to:
  /// **'Sign in to see notifications.'**
  String get signInToSeeNotifications;

  /// No description provided for @couldNotLoadNotifications.
  ///
  /// In en, this message translates to:
  /// **'Could not load notifications.'**
  String get couldNotLoadNotifications;

  /// No description provided for @noNotificationsYet.
  ///
  /// In en, this message translates to:
  /// **'No notifications yet.'**
  String get noNotificationsYet;

  /// No description provided for @notifyEmergencyContacts.
  ///
  /// In en, this message translates to:
  /// **'Notify emergency contacts'**
  String get notifyEmergencyContacts;

  /// No description provided for @signInToNotifyYourContacts.
  ///
  /// In en, this message translates to:
  /// **'Sign in to notify your contacts.'**
  String get signInToNotifyYourContacts;

  /// No description provided for @notifyYourEmergencyContacts.
  ///
  /// In en, this message translates to:
  /// **'Notify your emergency contacts'**
  String get notifyYourEmergencyContacts;

  /// No description provided for @smsAndCallsOpenInYourPhoneAppThisScreenDoesNotSendThemByItse.
  ///
  /// In en, this message translates to:
  /// **'SMS and calls open in your phone app. This screen does not send them by itself.'**
  String get smsAndCallsOpenInYourPhoneAppThisScreenDoesNotSendThemByItse;

  /// No description provided for @couldNotLoadContacts.
  ///
  /// In en, this message translates to:
  /// **'Could not load contacts.'**
  String get couldNotLoadContacts;

  /// No description provided for @noEmergencyContactsSavedYet.
  ///
  /// In en, this message translates to:
  /// **'No emergency contacts saved yet.'**
  String get noEmergencyContactsSavedYet;

  /// No description provided for @sms.
  ///
  /// In en, this message translates to:
  /// **'SMS'**
  String get sms;

  /// No description provided for @cannotOpenTheSmsApp.
  ///
  /// In en, this message translates to:
  /// **'Cannot open the SMS app'**
  String get cannotOpenTheSmsApp;

  /// No description provided for @cannotOpenTheDialer.
  ///
  /// In en, this message translates to:
  /// **'Cannot open the dialer'**
  String get cannotOpenTheDialer;

  /// No description provided for @appFeedbackBugsSuggestions.
  ///
  /// In en, this message translates to:
  /// **'App feedback, bugs & suggestions'**
  String get appFeedbackBugsSuggestions;

  /// No description provided for @recentFeedback.
  ///
  /// In en, this message translates to:
  /// **'Recent feedback'**
  String get recentFeedback;

  /// No description provided for @sendFeedback.
  ///
  /// In en, this message translates to:
  /// **'Send Feedback'**
  String get sendFeedback;

  /// No description provided for @unableToLoadFeedback.
  ///
  /// In en, this message translates to:
  /// **'Unable to load feedback'**
  String get unableToLoadFeedback;

  /// No description provided for @noFeedbackYet.
  ///
  /// In en, this message translates to:
  /// **'No feedback yet'**
  String get noFeedbackYet;

  /// No description provided for @reportABugSuggestAnImprovementOrSendFeedback.
  ///
  /// In en, this message translates to:
  /// **'Report a bug, suggest an improvement, or send feedback'**
  String get reportABugSuggestAnImprovementOrSendFeedback;

  /// No description provided for @feedbackSubmittedThankYou.
  ///
  /// In en, this message translates to:
  /// **'Feedback submitted. Thank you!'**
  String get feedbackSubmittedThankYou;

  /// No description provided for @appFeedbackReports.
  ///
  /// In en, this message translates to:
  /// **'App feedback & reports'**
  String get appFeedbackReports;

  /// No description provided for @reportABugSuggestAnImprovementOrShareFeedback.
  ///
  /// In en, this message translates to:
  /// **'Report a bug, suggest an improvement, or share feedback.'**
  String get reportABugSuggestAnImprovementOrShareFeedback;

  /// No description provided for @type.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get type;

  /// No description provided for @ifSomeoneIsInDangerUseSosInsteadOfThisForm.
  ///
  /// In en, this message translates to:
  /// **'If someone is in danger, use SOS instead of this form.'**
  String get ifSomeoneIsInDangerUseSosInsteadOfThisForm;

  /// No description provided for @submitFeedback.
  ///
  /// In en, this message translates to:
  /// **'Submit feedback'**
  String get submitFeedback;

  /// No description provided for @submissions.
  ///
  /// In en, this message translates to:
  /// **'Submissions'**
  String get submissions;

  /// No description provided for @resolved.
  ///
  /// In en, this message translates to:
  /// **'Resolved'**
  String get resolved;

  /// No description provided for @eGMapNotLoadingCrashOnLogin.
  ///
  /// In en, this message translates to:
  /// **'e.g. Map not loading, crash on login'**
  String get eGMapNotLoadingCrashOnLogin;

  /// No description provided for @describeTheBugIssueOrSuggestion.
  ///
  /// In en, this message translates to:
  /// **'Describe the bug, issue, or suggestion...'**
  String get describeTheBugIssueOrSuggestion;

  /// No description provided for @checkInWalkStartedYouCanStopItAnyTime.
  ///
  /// In en, this message translates to:
  /// **'Check-in walk started. You can stop it any time.'**
  String get checkInWalkStartedYouCanStopItAnyTime;

  /// No description provided for @faster.
  ///
  /// In en, this message translates to:
  /// **'Faster'**
  String get faster;

  /// No description provided for @safer.
  ///
  /// In en, this message translates to:
  /// **'Safer'**
  String get safer;

  /// No description provided for @fewerHarassmentReports.
  ///
  /// In en, this message translates to:
  /// **'Fewer harassment reports'**
  String get fewerHarassmentReports;

  /// No description provided for @litRoadsCountOnlyWhereOpenstreetmapHasLightingUnknownIsNotTr.
  ///
  /// In en, this message translates to:
  /// **'Lit roads count only where OpenStreetMap has lighting. Unknown is not treated as dark.'**
  String get litRoadsCountOnlyWhereOpenstreetmapHasLightingUnknownIsNotTr;

  /// No description provided for @suggestionsUseCommunityReportsTheyAreNotAPromiseThatARoadIsS.
  ///
  /// In en, this message translates to:
  /// **'Suggestions use community reports. They are not a promise that a road is safe.'**
  String get suggestionsUseCommunityReportsTheyAreNotAPromiseThatARoadIsS;

  /// No description provided for @startCheckInWalk.
  ///
  /// In en, this message translates to:
  /// **'Start check-in walk'**
  String get startCheckInWalk;

  /// No description provided for @stopWalk.
  ///
  /// In en, this message translates to:
  /// **'Stop walk'**
  String get stopWalk;

  /// No description provided for @sendSosNow.
  ///
  /// In en, this message translates to:
  /// **'Send SOS now'**
  String get sendSosNow;

  /// No description provided for @whereTo.
  ///
  /// In en, this message translates to:
  /// **'Where to?'**
  String get whereTo;

  /// No description provided for @turnOnSafeTimerInAiPrivacySettingsToUseThisOptionalFeature.
  ///
  /// In en, this message translates to:
  /// **'Turn on Safe timer in AI & privacy settings to use this optional feature.'**
  String get turnOnSafeTimerInAiPrivacySettingsToUseThisOptionalFeature;

  /// No description provided for @startTimer.
  ///
  /// In en, this message translates to:
  /// **'Start timer'**
  String get startTimer;

  /// No description provided for @iMSafeCancelTimer.
  ///
  /// In en, this message translates to:
  /// **'I\'m safe — cancel timer'**
  String get iMSafeCancelTimer;

  /// No description provided for @pasteAMessageDoNotIncludeYourPinOrOtpNothingIsSaved.
  ///
  /// In en, this message translates to:
  /// **'Paste a message. Do not include your PIN or OTP. Nothing is saved.'**
  String get pasteAMessageDoNotIncludeYourPinOrOtpNothingIsSaved;

  /// No description provided for @ifTheCheckIsOfflineDoNotTrustTheMessageNeverShareAPin.
  ///
  /// In en, this message translates to:
  /// **'If the check is offline, do not trust the message. Never share a PIN.'**
  String get ifTheCheckIsOfflineDoNotTrustTheMessageNeverShareAPin;

  /// No description provided for @pasteTheSms.
  ///
  /// In en, this message translates to:
  /// **'Paste the SMS'**
  String get pasteTheSms;

  /// No description provided for @emergencySos.
  ///
  /// In en, this message translates to:
  /// **'Emergency SOS'**
  String get emergencySos;

  /// No description provided for @thisSavesAnSosInTheAppAndNotifiesNearbyAppUsersAndYourContac.
  ///
  /// In en, this message translates to:
  /// **'This saves an SOS in the app and notifies nearby app users and your contacts. It does not contact police or emergency services. Call 999 for that.'**
  String get thisSavesAnSosInTheAppAndNotifiesNearbyAppUsersAndYourContac;

  /// No description provided for @communityReportAreas.
  ///
  /// In en, this message translates to:
  /// **'Community report areas'**
  String get communityReportAreas;

  /// No description provided for @basedOnCommunityReportsNotOfficialCrimeDataEmptyAreasAreNoRe.
  ///
  /// In en, this message translates to:
  /// **'Based on community reports, not official crime data. Empty areas are \"No reports yet\", not safe.'**
  String get basedOnCommunityReportsNotOfficialCrimeDataEmptyAreasAreNoRe;

  /// No description provided for @harassmentOnly.
  ///
  /// In en, this message translates to:
  /// **'Harassment only'**
  String get harassmentOnly;

  /// No description provided for @emptyCellsAreStillNoReportsYet.
  ///
  /// In en, this message translates to:
  /// **'Empty cells are still \"No reports yet\".'**
  String get emptyCellsAreStillNoReportsYet;

  /// No description provided for @afternoon.
  ///
  /// In en, this message translates to:
  /// **'Afternoon'**
  String get afternoon;

  /// No description provided for @evening.
  ///
  /// In en, this message translates to:
  /// **'Evening'**
  String get evening;

  /// No description provided for @night.
  ///
  /// In en, this message translates to:
  /// **'Night'**
  String get night;

  /// No description provided for @noReportsYet.
  ///
  /// In en, this message translates to:
  /// **'No reports yet'**
  String get noReportsYet;

  /// No description provided for @areasWithNoReportsAreUnlabeledNeverShownAsSafe.
  ///
  /// In en, this message translates to:
  /// **'Areas with no reports are unlabeled — never shown as safe.'**
  String get areasWithNoReportsAreUnlabeledNeverShownAsSafe;

  /// No description provided for @aiPrivacy.
  ///
  /// In en, this message translates to:
  /// **'AI & privacy'**
  String get aiPrivacy;

  /// No description provided for @onDeviceHelpersStayOffUntilYouOptInAlertTextCanBeClassifiedO.
  ///
  /// In en, this message translates to:
  /// **'On-device helpers stay off until you opt in. Alert text can be classified on this phone. Exact location, name, phone, and microphone audio are not sent to an AI service. Cloud AI is not used on the free plan.'**
  String get onDeviceHelpersStayOffUntilYouOptInAlertTextCanBeClassifiedO;

  /// No description provided for @voiceKeyword.
  ///
  /// In en, this message translates to:
  /// **'Voice keyword'**
  String get voiceKeyword;

  /// No description provided for @offNoVoiceModelIsInstalledAndAudioIsNeverRecordedOrUploaded.
  ///
  /// In en, this message translates to:
  /// **'Off. No voice model is installed, and audio is never recorded or uploaded.'**
  String get offNoVoiceModelIsInstalledAndAudioIsNeverRecordedOrUploaded;

  /// No description provided for @openReportAreas.
  ///
  /// In en, this message translates to:
  /// **'Open report areas'**
  String get openReportAreas;

  /// No description provided for @openRouteSuggestions.
  ///
  /// In en, this message translates to:
  /// **'Open route suggestions'**
  String get openRouteSuggestions;

  /// No description provided for @openSafetyNotes.
  ///
  /// In en, this message translates to:
  /// **'Open safety notes'**
  String get openSafetyNotes;

  /// No description provided for @openWomenSafety.
  ///
  /// In en, this message translates to:
  /// **'Open women safety'**
  String get openWomenSafety;

  /// No description provided for @hiddenUntilThisSwitchIsOnTheHomeCardUsesTheSameSwitch.
  ///
  /// In en, this message translates to:
  /// **'Hidden until this switch is on. The home card uses the same switch.'**
  String get hiddenUntilThisSwitchIsOnTheHomeCardUsesTheSameSwitch;

  /// No description provided for @gestureRecorder.
  ///
  /// In en, this message translates to:
  /// **'Gesture recorder'**
  String get gestureRecorder;

  /// No description provided for @debugOnlyAudioIsNotRecorded.
  ///
  /// In en, this message translates to:
  /// **'Debug only. Audio is not recorded.'**
  String get debugOnlyAudioIsNotRecorded;

  /// No description provided for @gestureRecorderDebug.
  ///
  /// In en, this message translates to:
  /// **'Gesture recorder (debug)'**
  String get gestureRecorderDebug;

  /// No description provided for @recordFallsOnlyOntoAMattressDoNotStoreAudio.
  ///
  /// In en, this message translates to:
  /// **'Record falls only onto a mattress. Do not store audio.'**
  String get recordFallsOnlyOntoAMattressDoNotStoreAudio;

  /// No description provided for @labelOtherRunFall.
  ///
  /// In en, this message translates to:
  /// **'label: other | run | fall'**
  String get labelOtherRunFall;

  /// No description provided for @personId.
  ///
  /// In en, this message translates to:
  /// **'person id'**
  String get personId;

  /// No description provided for @impactThisWeek.
  ///
  /// In en, this message translates to:
  /// **'Impact (this week)'**
  String get impactThisWeek;

  /// No description provided for @countsAreCommunityReportsOnlyEmptyAreasAreNoReportsYetNeverS.
  ///
  /// In en, this message translates to:
  /// **'Counts are community reports only. Empty areas are \"No reports yet\", never safe.'**
  String get countsAreCommunityReportsOnlyEmptyAreasAreNoReportsYetNeverS;

  /// No description provided for @takePhoto2.
  ///
  /// In en, this message translates to:
  /// **'Take photo'**
  String get takePhoto2;

  /// No description provided for @chooseFromGallery.
  ///
  /// In en, this message translates to:
  /// **'Choose from gallery'**
  String get chooseFromGallery;

  /// No description provided for @changePassword.
  ///
  /// In en, this message translates to:
  /// **'Change Password'**
  String get changePassword;

  /// No description provided for @update.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get update;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @optionalOnDeviceHelpers.
  ///
  /// In en, this message translates to:
  /// **'Optional on-device helpers'**
  String get optionalOnDeviceHelpers;

  /// No description provided for @impact.
  ///
  /// In en, this message translates to:
  /// **'Impact'**
  String get impact;

  /// No description provided for @anonymousWeeklyReportCounts.
  ///
  /// In en, this message translates to:
  /// **'Anonymous weekly report counts'**
  String get anonymousWeeklyReportCounts;

  /// No description provided for @emergencyAlertNotifications.
  ///
  /// In en, this message translates to:
  /// **'Emergency alert notifications'**
  String get emergencyAlertNotifications;

  /// No description provided for @silentSosMode.
  ///
  /// In en, this message translates to:
  /// **'Silent SOS mode'**
  String get silentSosMode;

  /// No description provided for @noAlertSoundWhenSosIsSent.
  ///
  /// In en, this message translates to:
  /// **'No alert sound when SOS is sent'**
  String get noAlertSoundWhenSosIsSent;

  /// No description provided for @locationSharingMode.
  ///
  /// In en, this message translates to:
  /// **'Location sharing mode'**
  String get locationSharingMode;

  /// No description provided for @always.
  ///
  /// In en, this message translates to:
  /// **'Always'**
  String get always;

  /// No description provided for @onlyDuringSos.
  ///
  /// In en, this message translates to:
  /// **'Only during SOS'**
  String get onlyDuringSos;

  /// No description provided for @off.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get off;

  /// No description provided for @stealthSosShakeTrigger.
  ///
  /// In en, this message translates to:
  /// **'Stealth SOS shake trigger'**
  String get stealthSosShakeTrigger;

  /// No description provided for @tripleShakeHardIn2sToTriggerSosSilentlyCooldown20sAppOpen.
  ///
  /// In en, this message translates to:
  /// **'Triple-shake hard in 2s to trigger SOS silently (cooldown: 20s, app open)'**
  String get tripleShakeHardIn2sToTriggerSosSilentlyCooldown20sAppOpen;

  /// No description provided for @notificationSoundTestPlayed.
  ///
  /// In en, this message translates to:
  /// **'🔔 Notification sound test played'**
  String get notificationSoundTestPlayed;

  /// No description provided for @testNotificationSound.
  ///
  /// In en, this message translates to:
  /// **'Test Notification Sound'**
  String get testNotificationSound;

  /// No description provided for @information.
  ///
  /// In en, this message translates to:
  /// **'Information'**
  String get information;

  /// No description provided for @pasheAchiHelpsUsersSendSosAlertsReportDangerAreasAndStayConn.
  ///
  /// In en, this message translates to:
  /// **'Pashe Achi helps users send SOS alerts, report danger areas, and stay connected with emergency contacts.'**
  String get pasheAchiHelpsUsersSendSosAlertsReportDangerAreasAndStayConn;

  /// No description provided for @logout.
  ///
  /// In en, this message translates to:
  /// **'Logout'**
  String get logout;

  /// No description provided for @areYouSureYouWantToLogout.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to logout?'**
  String get areYouSureYouWantToLogout;

  /// No description provided for @editProfile.
  ///
  /// In en, this message translates to:
  /// **'Edit Profile'**
  String get editProfile;

  /// No description provided for @accountSettings.
  ///
  /// In en, this message translates to:
  /// **'Account Settings'**
  String get accountSettings;

  /// No description provided for @currentPassword.
  ///
  /// In en, this message translates to:
  /// **'Current password'**
  String get currentPassword;

  /// No description provided for @newPassword.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get newPassword;

  /// No description provided for @confirmNewPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm new password'**
  String get confirmNewPassword;

  /// No description provided for @failedToUploadProfileImage.
  ///
  /// In en, this message translates to:
  /// **'Failed to upload profile image'**
  String get failedToUploadProfileImage;

  /// No description provided for @profilePhotoUpdated.
  ///
  /// In en, this message translates to:
  /// **'Profile photo updated'**
  String get profilePhotoUpdated;

  /// No description provided for @passwordUpdated.
  ///
  /// In en, this message translates to:
  /// **'Password updated'**
  String get passwordUpdated;

  /// No description provided for @profileUpdatedSuccessfully.
  ///
  /// In en, this message translates to:
  /// **'Profile updated successfully'**
  String get profileUpdatedSuccessfully;

  /// No description provided for @updateProfile.
  ///
  /// In en, this message translates to:
  /// **'Update Profile'**
  String get updateProfile;

  /// No description provided for @editYourProfile.
  ///
  /// In en, this message translates to:
  /// **'Edit Your Profile'**
  String get editYourProfile;

  /// No description provided for @saveChanges.
  ///
  /// In en, this message translates to:
  /// **'Save Changes'**
  String get saveChanges;

  /// No description provided for @alternativePhoneNumber.
  ///
  /// In en, this message translates to:
  /// **'Alternative Phone Number'**
  String get alternativePhoneNumber;

  /// No description provided for @ageRange.
  ///
  /// In en, this message translates to:
  /// **'Age Range'**
  String get ageRange;

  /// No description provided for @gender.
  ///
  /// In en, this message translates to:
  /// **'Gender'**
  String get gender;

  /// No description provided for @bloodGroup.
  ///
  /// In en, this message translates to:
  /// **'Blood Group'**
  String get bloodGroup;

  /// No description provided for @cityArea.
  ///
  /// In en, this message translates to:
  /// **'City / Area'**
  String get cityArea;

  /// No description provided for @occupationType.
  ///
  /// In en, this message translates to:
  /// **'Occupation Type'**
  String get occupationType;

  /// No description provided for @workplaceInstitutionName.
  ///
  /// In en, this message translates to:
  /// **'Workplace / Institution Name'**
  String get workplaceInstitutionName;

  /// No description provided for @emergencyNote.
  ///
  /// In en, this message translates to:
  /// **'Emergency Note'**
  String get emergencyNote;

  /// No description provided for @ifFoundPleaseContactOrCriticalInstruction.
  ///
  /// In en, this message translates to:
  /// **'If found, please contact... or critical instruction'**
  String get ifFoundPleaseContactOrCriticalInstruction;

  /// No description provided for @pasheAchi.
  ///
  /// In en, this message translates to:
  /// **'PASHE ACHI'**
  String get pasheAchi;

  /// No description provided for @staySafeStayAlert.
  ///
  /// In en, this message translates to:
  /// **'Stay safe, stay alert'**
  String get staySafeStayAlert;

  /// No description provided for @createdBy.
  ///
  /// In en, this message translates to:
  /// **'CREATED BY'**
  String get createdBy;

  /// No description provided for @raneshDasRik.
  ///
  /// In en, this message translates to:
  /// **'Ranesh Das Rik'**
  String get raneshDasRik;

  /// No description provided for @nextTimeTheAppOpensItLooksLikeACalculatorYourSecondCodeSends.
  ///
  /// In en, this message translates to:
  /// **'Next time the app opens, it looks like a calculator. Your second code sends a silent SOS.'**
  String get nextTimeTheAppOpensItLooksLikeACalculatorYourSecondCodeSends;

  /// No description provided for @ifSomeoneForcesYouToOpenTheAppTypeYourSecondCodeAndPressEqua.
  ///
  /// In en, this message translates to:
  /// **'If someone forces you to open the app, type your second code and press equals. The app shows a weather screen and alerts your circle. The icon and name can still say Pashe Achi. Changing those is future work.'**
  String get ifSomeoneForcesYouToOpenTheAppTypeYourSecondCodeAndPressEqua;

  /// No description provided for @saveCodes.
  ///
  /// In en, this message translates to:
  /// **'Save codes'**
  String get saveCodes;

  /// No description provided for @removeCodes.
  ///
  /// In en, this message translates to:
  /// **'Remove codes'**
  String get removeCodes;

  /// No description provided for @calculatorLock.
  ///
  /// In en, this message translates to:
  /// **'Calculator lock'**
  String get calculatorLock;

  /// No description provided for @unlockCode.
  ///
  /// In en, this message translates to:
  /// **'Unlock code'**
  String get unlockCode;

  /// No description provided for @secondCode.
  ///
  /// In en, this message translates to:
  /// **'Second code'**
  String get secondCode;

  /// No description provided for @ifYouDoNotConfirmAScheduledJobTellsYourCircleThatJobCanBeDel.
  ///
  /// In en, this message translates to:
  /// **'If you do not confirm, a scheduled job tells your circle. That job can be delayed by many minutes. It is a safety net, not a guarantee. The phone does not need to stay on for that message.'**
  String get ifYouDoNotConfirmAScheduledJobTellsYourCircleThatJobCanBeDel;

  /// No description provided for @startCheckIn.
  ///
  /// In en, this message translates to:
  /// **'Start check-in'**
  String get startCheckIn;

  /// No description provided for @endWithCode.
  ///
  /// In en, this message translates to:
  /// **'End with code'**
  String get endWithCode;

  /// No description provided for @reminder.
  ///
  /// In en, this message translates to:
  /// **'Reminder'**
  String get reminder;

  /// No description provided for @checkIn.
  ///
  /// In en, this message translates to:
  /// **'Check-in'**
  String get checkIn;

  /// No description provided for @code.
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get code;

  /// No description provided for @peopleJoinByScanningACodePhoneNumbersAreNotSharedTheCodeExpi.
  ///
  /// In en, this message translates to:
  /// **'People join by scanning a code. Phone numbers are not shared. The code expires in 10 minutes.'**
  String get peopleJoinByScanningACodePhoneNumbersAreNotSharedTheCodeExpi;

  /// No description provided for @showInviteCode.
  ///
  /// In en, this message translates to:
  /// **'Show invite code'**
  String get showInviteCode;

  /// No description provided for @scanSomeoneSCode.
  ///
  /// In en, this message translates to:
  /// **'Scan someone\'s code'**
  String get scanSomeoneSCode;

  /// No description provided for @contactsWhoDoNotHaveTheAppCanStillBeReachedFromSosAfterYouCo.
  ///
  /// In en, this message translates to:
  /// **'Contacts who do not have the app can still be reached from SOS after you confirm an SMS.'**
  String get contactsWhoDoNotHaveTheAppCanStillBeReachedFromSosAfterYouCo;

  /// No description provided for @youJoinedTheirCircle.
  ///
  /// In en, this message translates to:
  /// **'You joined their circle.'**
  String get youJoinedTheirCircle;

  /// No description provided for @trustedCircle.
  ///
  /// In en, this message translates to:
  /// **'Trusted circle'**
  String get trustedCircle;

  /// No description provided for @scanInvite.
  ///
  /// In en, this message translates to:
  /// **'Scan invite'**
  String get scanInvite;

  /// No description provided for @doNotDeleteTheMessagesDoNotPayOrSendMorePhotosThisCheckDoesN.
  ///
  /// In en, this message translates to:
  /// **'Do not delete the messages. Do not pay or send more photos. This check does not store the message. After you save evidence, you can ask 109 and the police cyber support unit for women. Confirm that unit\'s current contact from an official page before you rely on a desk number.'**
  String get doNotDeleteTheMessagesDoNotPayOrSendMorePhotosThisCheckDoesN;

  /// No description provided for @lookAtThisMessage.
  ///
  /// In en, this message translates to:
  /// **'Look at this message'**
  String get lookAtThisMessage;

  /// No description provided for @call109.
  ///
  /// In en, this message translates to:
  /// **'Call 109'**
  String get call109;

  /// No description provided for @stopnciiOrgCanHashIntimateImagesOnADeviceSoPlatformsCanBlock.
  ///
  /// In en, this message translates to:
  /// **'StopNCII.org can hash intimate images on a device so platforms can block them. Check that it is available before you recommend it.'**
  String get stopnciiOrgCanHashIntimateImagesOnADeviceSoPlatformsCanBlock;

  /// No description provided for @onlineThreats.
  ///
  /// In en, this message translates to:
  /// **'Online threats'**
  String get onlineThreats;

  /// No description provided for @pasteTheMessage.
  ///
  /// In en, this message translates to:
  /// **'Paste the message'**
  String get pasteTheMessage;

  /// No description provided for @filesStayOnThisPhoneEncryptedAHashChainShowsIfAnEarlierItemW.
  ///
  /// In en, this message translates to:
  /// **'Files stay on this phone, encrypted. A hash chain shows if an earlier item was changed. That is not a promise a court will accept it. Ask a lawyer or the 109 helpline how to use it. A phone an abuser can unlock can still be a risk, which is why this sits behind the calculator lock and a hidden preview.'**
  String get filesStayOnThisPhoneEncryptedAHashChainShowsIfAnEarlierItemW;

  /// No description provided for @photo.
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get photo;

  /// No description provided for @note.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get note;

  /// No description provided for @textNote.
  ///
  /// In en, this message translates to:
  /// **'Text note'**
  String get textNote;

  /// No description provided for @recordingThisIndicatorStaysVisibleUntilYouStop.
  ///
  /// In en, this message translates to:
  /// **'Recording. This indicator stays visible until you stop.'**
  String get recordingThisIndicatorStaysVisibleUntilYouStop;

  /// No description provided for @share.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get share;

  /// No description provided for @evidenceVault.
  ///
  /// In en, this message translates to:
  /// **'Evidence vault'**
  String get evidenceVault;

  /// No description provided for @theCallWillAppearWhileThisAppIsOpen.
  ///
  /// In en, this message translates to:
  /// **'The call will appear while this app is open.'**
  String get theCallWillAppearWhileThisAppIsOpen;

  /// No description provided for @thisWorksWhileTheAppIsOpenItIsAWayToLeaveASituationItIsNotAR.
  ///
  /// In en, this message translates to:
  /// **'This works while the app is open. It is a way to leave a situation. It is not a real phone call.'**
  String get thisWorksWhileTheAppIsOpenItIsAWayToLeaveASituationItIsNotAR;

  /// No description provided for @fakeCall.
  ///
  /// In en, this message translates to:
  /// **'Fake call'**
  String get fakeCall;

  /// No description provided for @callerName.
  ///
  /// In en, this message translates to:
  /// **'Caller name'**
  String get callerName;

  /// No description provided for @addSomeoneToYourCircleFirst.
  ///
  /// In en, this message translates to:
  /// **'Add someone to your circle first.'**
  String get addSomeoneToYourCircleFirst;

  /// No description provided for @exactLocationGoesOnlyToYourCircleUpdatesAboutEvery15SecondsF.
  ///
  /// In en, this message translates to:
  /// **'Exact location goes only to your circle. Updates about every 15 seconds, for up to 2 hours.'**
  String get exactLocationGoesOnlyToYourCircleUpdatesAboutEvery15SecondsF;

  /// No description provided for @startSharing.
  ///
  /// In en, this message translates to:
  /// **'Start sharing'**
  String get startSharing;

  /// No description provided for @stopSharing.
  ///
  /// In en, this message translates to:
  /// **'Stop sharing'**
  String get stopSharing;

  /// No description provided for @sharesYouCanSee.
  ///
  /// In en, this message translates to:
  /// **'Shares you can see'**
  String get sharesYouCanSee;

  /// No description provided for @signInToViewAShare.
  ///
  /// In en, this message translates to:
  /// **'Sign in to view a share.'**
  String get signInToViewAShare;

  /// No description provided for @noActiveShareFromYourCircle.
  ///
  /// In en, this message translates to:
  /// **'No active share from your circle.'**
  String get noActiveShareFromYourCircle;

  /// No description provided for @liveLocation.
  ///
  /// In en, this message translates to:
  /// **'Live location'**
  String get liveLocation;

  /// No description provided for @lastLocation.
  ///
  /// In en, this message translates to:
  /// **'Last location'**
  String get lastLocation;

  /// No description provided for @call109ToConfirmTheNearestCentreBeforeYouTravelTheBundledLis.
  ///
  /// In en, this message translates to:
  /// **'Call 109 to confirm the nearest centre before you travel. The bundled list can be out of date.'**
  String get call109ToConfirmTheNearestCentreBeforeYouTravelTheBundledLis;

  /// No description provided for @noCentreIsInTheListYetCall109AndAskWhichHospitalHasACrisisCe.
  ///
  /// In en, this message translates to:
  /// **'No centre is in the list yet. Call 109 and ask which hospital has a crisis centre.'**
  String get noCentreIsInTheListYetCall109AndAskWhichHospitalHasACrisisCe;

  /// No description provided for @oneStopCrisisCentres.
  ///
  /// In en, this message translates to:
  /// **'One-Stop Crisis Centres'**
  String get oneStopCrisisCentres;

  /// No description provided for @quickExit.
  ///
  /// In en, this message translates to:
  /// **'Quick exit'**
  String get quickExit;

  /// No description provided for @addACircleMemberFirst.
  ///
  /// In en, this message translates to:
  /// **'Add a circle member first.'**
  String get addACircleMemberFirst;

  /// No description provided for @noDestinationFound.
  ///
  /// In en, this message translates to:
  /// **'No destination found.'**
  String get noDestinationFound;

  /// No description provided for @theRideRouteNeedsAnOpenrouteserviceKey.
  ///
  /// In en, this message translates to:
  /// **'The ride route needs an OpenRouteService key.'**
  String get theRideRouteNeedsAnOpenrouteserviceKey;

  /// No description provided for @arrived.
  ///
  /// In en, this message translates to:
  /// **'Arrived?'**
  String get arrived;

  /// No description provided for @ifYouAreThereSharingCanStop.
  ///
  /// In en, this message translates to:
  /// **'If you are there, sharing can stop.'**
  String get ifYouAreThereSharingCanStop;

  /// No description provided for @notYet.
  ///
  /// In en, this message translates to:
  /// **'Not yet'**
  String get notYet;

  /// No description provided for @thePhotoAndPlateAreVisibleOnlyToYourCircleDeviationOrAStopLo.
  ///
  /// In en, this message translates to:
  /// **'The photo and plate are visible only to your circle. Deviation or a stop longer than 5 minutes asks if you are OK before any SOS.'**
  String get thePhotoAndPlateAreVisibleOnlyToYourCircleDeviationOrAStopLo;

  /// No description provided for @cng.
  ///
  /// In en, this message translates to:
  /// **'CNG'**
  String get cng;

  /// No description provided for @rickshaw.
  ///
  /// In en, this message translates to:
  /// **'Rickshaw'**
  String get rickshaw;

  /// No description provided for @rideShare.
  ///
  /// In en, this message translates to:
  /// **'Ride-share'**
  String get rideShare;

  /// No description provided for @startRideCheckIn.
  ///
  /// In en, this message translates to:
  /// **'Start ride check-in'**
  String get startRideCheckIn;

  /// No description provided for @ride.
  ///
  /// In en, this message translates to:
  /// **'Ride'**
  String get ride;

  /// No description provided for @rideCheckIn.
  ///
  /// In en, this message translates to:
  /// **'Ride check-in'**
  String get rideCheckIn;

  /// No description provided for @plateAsYouTypeIt.
  ///
  /// In en, this message translates to:
  /// **'Plate, as you type it'**
  String get plateAsYouTypeIt;

  /// No description provided for @destination.
  ///
  /// In en, this message translates to:
  /// **'Destination'**
  String get destination;

  /// No description provided for @didYouScream.
  ///
  /// In en, this message translates to:
  /// **'Did you scream?'**
  String get didYouScream;

  /// No description provided for @thisIsExperimentalAndOffUntilYouTurnItOnAudioIsNotStoredOrUp.
  ///
  /// In en, this message translates to:
  /// **'This is experimental and off until you turn it on. Audio is not stored or uploaded. Crowds, children, and television can trigger it, so it always asks before SOS. It only listens while this app process is open.'**
  String get thisIsExperimentalAndOffUntilYouTurnItOnAudioIsNotStoredOrUp;

  /// No description provided for @listenWhileThisScreenIsOpen.
  ///
  /// In en, this message translates to:
  /// **'Listen while this screen is open'**
  String get listenWhileThisScreenIsOpen;

  /// No description provided for @screamDetection.
  ///
  /// In en, this message translates to:
  /// **'Scream detection'**
  String get screamDetection;

  /// No description provided for @aLoudAlarmCanDeterSomeoneOrMakeASituationWorseItStartsOnlyWh.
  ///
  /// In en, this message translates to:
  /// **'A loud alarm can deter someone or make a situation worse. It starts only when you tap, and it never starts by itself.'**
  String get aLoudAlarmCanDeterSomeoneOrMakeASituationWorseItStartsOnlyWh;

  /// No description provided for @siren.
  ///
  /// In en, this message translates to:
  /// **'Siren'**
  String get siren;

  /// No description provided for @draftSavedOnThisPhone.
  ///
  /// In en, this message translates to:
  /// **'Draft saved on this phone.'**
  String get draftSavedOnThisPhone;

  /// No description provided for @nothingIsUploadedShareOnlyIfYouChooseToThisIsADraftNotAFiled.
  ///
  /// In en, this message translates to:
  /// **'Nothing is uploaded. Share only if you choose to. This is a draft, not a filed case.'**
  String get nothingIsUploadedShareOnlyIfYouChooseToThisIsADraftNotAFiled;

  /// No description provided for @improveTheWordingWithAi.
  ///
  /// In en, this message translates to:
  /// **'Improve the wording with AI'**
  String get improveTheWordingWithAi;

  /// No description provided for @offByDefaultTheTextWouldLeaveThePhoneRemoveNamesPhoneNumbers.
  ///
  /// In en, this message translates to:
  /// **'Off by default. The text would leave the phone. Remove names, phone numbers, and ID numbers first.'**
  String get offByDefaultTheTextWouldLeaveThePhoneRemoveNamesPhoneNumbers;

  /// No description provided for @saveDraft.
  ///
  /// In en, this message translates to:
  /// **'Save draft'**
  String get saveDraft;

  /// No description provided for @makePdfAndShare.
  ///
  /// In en, this message translates to:
  /// **'Make PDF and share'**
  String get makePdfAndShare;

  /// No description provided for @statementDraft.
  ///
  /// In en, this message translates to:
  /// **'Statement draft'**
  String get statementDraft;

  /// No description provided for @dateAndTime.
  ///
  /// In en, this message translates to:
  /// **'Date and time'**
  String get dateAndTime;

  /// No description provided for @place.
  ///
  /// In en, this message translates to:
  /// **'Place'**
  String get place;

  /// No description provided for @whatHappenedInYourWords.
  ///
  /// In en, this message translates to:
  /// **'What happened, in your words'**
  String get whatHappenedInYourWords;

  /// No description provided for @personInvolvedIfYouWantToIncludeThem.
  ///
  /// In en, this message translates to:
  /// **'Person involved, if you want to include them'**
  String get personInvolvedIfYouWantToIncludeThem;

  /// No description provided for @witnesses.
  ///
  /// In en, this message translates to:
  /// **'Witnesses'**
  String get witnesses;

  /// No description provided for @addAnEmergencyContactFirstNothingIsSentUntilYouPressSend.
  ///
  /// In en, this message translates to:
  /// **'Add an emergency contact first. Nothing is sent until you press send.'**
  String get addAnEmergencyContactFirstNothingIsSentUntilYouPressSend;

  /// No description provided for @checkingIn.
  ///
  /// In en, this message translates to:
  /// **'Checking in'**
  String get checkingIn;

  /// No description provided for @thisAppCannotStopADeterminedOffenderItCanAlertPeopleYouTrust.
  ///
  /// In en, this message translates to:
  /// **'This app cannot stop a determined offender. It can alert people you trust, help you leave a situation, keep notes on this phone, and point you to 999 and 109.'**
  String get thisAppCannotStopADeterminedOffenderItCanAlertPeopleYouTrust;

  /// No description provided for @womenSafety2.
  ///
  /// In en, this message translates to:
  /// **'Women Safety'**
  String get womenSafety2;

  /// No description provided for @nationalEmergency999.
  ///
  /// In en, this message translates to:
  /// **'National emergency 999'**
  String get nationalEmergency999;

  /// No description provided for @womenAndChildrenHelpline109.
  ///
  /// In en, this message translates to:
  /// **'Women and children helpline 109'**
  String get womenAndChildrenHelpline109;

  /// No description provided for @flood.
  ///
  /// In en, this message translates to:
  /// **'Flood'**
  String get flood;

  /// No description provided for @roadAccident.
  ///
  /// In en, this message translates to:
  /// **'Road accident'**
  String get roadAccident;

  /// No description provided for @theft.
  ///
  /// In en, this message translates to:
  /// **'Theft'**
  String get theft;

  /// No description provided for @oneStopCrisisCentre.
  ///
  /// In en, this message translates to:
  /// **'One-Stop Crisis Centre'**
  String get oneStopCrisisCentre;

  /// No description provided for @onlineHarassment.
  ///
  /// In en, this message translates to:
  /// **'Online harassment'**
  String get onlineHarassment;

  /// No description provided for @bystanderHelp.
  ///
  /// In en, this message translates to:
  /// **'Bystander help'**
  String get bystanderHelp;

  /// No description provided for @workplaceOrCampusComplaint.
  ///
  /// In en, this message translates to:
  /// **'Workplace or campus complaint'**
  String get workplaceOrCampusComplaint;

  /// No description provided for @whenSomeoneMayHurtThemselves.
  ///
  /// In en, this message translates to:
  /// **'When someone may hurt themselves'**
  String get whenSomeoneMayHurtThemselves;

  /// No description provided for @waterloggingAndElectricity.
  ///
  /// In en, this message translates to:
  /// **'Waterlogging and electricity'**
  String get waterloggingAndElectricity;

  /// No description provided for @lightning.
  ///
  /// In en, this message translates to:
  /// **'Lightning'**
  String get lightning;

  /// No description provided for @heatIllness.
  ///
  /// In en, this message translates to:
  /// **'Heat illness'**
  String get heatIllness;

  /// No description provided for @earthquake.
  ///
  /// In en, this message translates to:
  /// **'Earthquake'**
  String get earthquake;

  /// No description provided for @mobileMoneyScamSteps.
  ///
  /// In en, this message translates to:
  /// **'Mobile money scam steps'**
  String get mobileMoneyScamSteps;

  /// No description provided for @refusals.
  ///
  /// In en, this message translates to:
  /// **'Refusals'**
  String get refusals;

  /// No description provided for @floodRain.
  ///
  /// In en, this message translates to:
  /// **'Flood / rain'**
  String get floodRain;

  /// No description provided for @heat.
  ///
  /// In en, this message translates to:
  /// **'Heat'**
  String get heat;

  /// No description provided for @storm.
  ///
  /// In en, this message translates to:
  /// **'Storm'**
  String get storm;

  /// No description provided for @air.
  ///
  /// In en, this message translates to:
  /// **'Air'**
  String get air;

  /// No description provided for @communityReports2.
  ///
  /// In en, this message translates to:
  /// **'Community reports'**
  String get communityReports2;

  /// No description provided for @riverFloodOutlook.
  ///
  /// In en, this message translates to:
  /// **'River flood outlook'**
  String get riverFloodOutlook;

  /// No description provided for @cycloneMajorAlert.
  ///
  /// In en, this message translates to:
  /// **'Cyclone / major alert'**
  String get cycloneMajorAlert;

  /// No description provided for @avoidsHighReportAreas.
  ///
  /// In en, this message translates to:
  /// **'Avoids high-report areas'**
  String get avoidsHighReportAreas;

  /// No description provided for @avoidsWaterloggedRoads.
  ///
  /// In en, this message translates to:
  /// **'Avoids waterlogged roads'**
  String get avoidsWaterloggedRoads;
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['bn', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {


  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'bn': return AppLocalizationsBn();
    case 'en': return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.'
  );
}
