import 'strings.dart';

/// English.
class AppStringsEn extends AppStrings {
  const AppStringsEn();

  @override
  String get languageCode => 'en';

  @override
  String plural(int n, {required String one, required String few, required String many}) =>
      n.abs() == 1 ? one : many;

  /// «1 hive», «3 hives».
  String _n(int n, String one, String other) => '$n ${n.abs() == 1 ? one : other}';

  // ---- Налаштування ----
  @override
  String get settingsTitle => 'Settings';
  @override
  String get settingsTabAccount => 'Account';
  @override
  String get settingsTabTemplates => 'Templates';
  @override
  String get settingsSecLook => 'General';
  @override
  String get settingsSecAccount => 'Account and data';
  @override
  String get accountHubSync => 'Backups and sync';
  @override
  String get accountHubAccountHint => 'Sign-in, security, delete account';

  // ---- Синхронізація ----
  @override
  String get syncSection => 'Sync';
  @override
  String get syncDisabled => 'Sync is not set up yet - data is only on this device';
  @override
  String get syncOffline => 'No connection to the server - changes are saved on the device';
  @override
  String syncPending(int n) => 'Waiting to be sent: ${_n(n, 'change', 'changes')}';
  @override
  String syncLastOk(String when) => 'Last sync: $when';
  @override
  String syncError(String details) => 'Sync error: $details';
  @override
  String get syncRunning => 'Syncing…';
  @override
  String get syncWaitingWifi => 'Waiting for Wi-Fi: sync over mobile data is off';
  @override
  String syncRejected(int n) => 'The server did not accept ${_n(n, 'change', 'changes')} (no access)';
  @override
  String get syncNeedsSignIn => 'Sign in with Google to sync data between phones';
  @override
  String get syncNow => 'Sync now';
  @override
  String get syncSignInAgain => 'Sign in again';
  @override
  String get syncSignInAgainHint =>
      'Your server session has ended (for example, if the account was deleted from another phone). '
      'Sign in again to keep syncing.';
  @override
  String get syncDone => 'Synced';
  @override
  String get syncMobile => 'Sync over mobile data';
  @override
  String get syncMobileWarnTitle => 'Mobile data';
  @override
  String get syncMobileWarnText =>
      'Usually sync is a few kilobytes per hour. At night the app sends a full '
      '(compressed) copy of the database and new stock photos to the server - that '
      'can be a few megabytes. If your data plan is limited, turn this off: then '
      'sync happens over Wi-Fi only.';
  @override
  String get serverRestore => 'Download from server';
  @override
  String get serverRestoreChoose => 'Which copy to download?';
  @override
  String get serverBackupsNone => 'There are no copies on the server yet - they appear every night';
  @override
  String serverBackupItem(String when, String size) => '$when · $size';
  @override
  String get serverRestoreTitle => 'Download data from the server?';
  @override
  String serverRestoreText(String when) =>
      'The data on this phone will be replaced with the server copy from $when. Before that, '
      'the app saves a copy of the current data here on the phone (you can see it in '
      '"Backups" and restore it from there).';
  @override
  String get serverRestoring => 'Downloading the copy from the server…';
  @override
  String get serverRestored => 'Data downloaded from the server';
  @override
  String serverRestoreFailed(String details) => 'Could not download: $details';
  @override
  String get firstLoginTitle => 'There is data both on the phone and on the server';
  @override
  String get firstLoginText =>
      'This phone already has apiaries, and so does your account on the server. What should we do with them?';
  @override
  String get firstLoginKeepPhone => 'Keep the phone data';
  @override
  String get firstLoginKeepPhoneHint => 'Server data that is not here will be deleted';
  @override
  String get firstLoginKeepServer => 'Keep the server data';
  @override
  String get firstLoginKeepServerHint =>
      'The server replaces the phone data (a copy is saved here first, in "Backups")';
  @override
  String get firstLoginMerge => 'Merge everything';
  @override
  String get firstLoginMergeHint => 'Everything from both sides is kept';
  @override
  String get firstLoginKeepPhoneConfirm =>
      'Server data that is not on this phone will be deleted - including on your other '
      'phones after they sync. Continue?';
  @override
  String get firstLoginKeepServerConfirm =>
      'The server data will replace the data on this phone. The current phone data is saved '
      'in "Backups" - you can restore it from there. Continue?';
  @override
  String get otherAccountTitle => 'The phone has data from another account';
  @override
  String get otherAccountText =>
      'The data on this phone was synced with another Google account. It cannot be mixed '
      'with this account.';
  @override
  String get otherAccountReplace => 'Download this account\'s data';
  @override
  String get otherAccountSignOut => 'Sign out';
  @override
  String get firstLoginDone => 'Done - data is syncing';
  @override
  String firstLoginFailed(String details) => 'Failed: $details';
  @override
  String get orientationSection => 'Screen orientation';
  @override
  List<String> get orientationLevels => const ['Auto', 'Portrait', 'Landscape'];
  @override
  String get inviteLinkButton => 'Create an invite link';
  @override
  String get inviteLinkHint =>
      'The link works once and is valid for 7 days. Send it in a messenger - the person opens it on their phone and becomes your helper right away.';
  @override
  String inviteLinkShare(String url) => 'Join my apiary in Vulyk (a Google account is needed):\n$url';
  @override
  String get inviteLinkCopied => 'Link copied - send it to your helper';
  @override
  String get inviteLinkTooMany => 'Too many active links - wait until they are used or expire.';
  @override
  String inviteLinkFailed(String details) => 'Could not create the link: $details';
  @override
  String get joinConfirmTitle => 'Apiary invitation';
  @override
  String get joinConfirmText => 'You have been invited to help with an apiary in Vulyk. Join?';
  @override
  String get joinConfirm => 'Join';
  @override
  String joinDone(String owner, List<String> apiaries) => apiaries.isEmpty
      ? 'Done: you are a helper${owner.isEmpty ? '' : ' ($owner)'}. The apiaries will appear in a minute.'
      : 'Done: you are a helper in ${apiaries.join(', ')}${owner.isEmpty ? '' : ' ($owner)'}. The apiaries will appear in a minute.';
  @override
  String get joinInvalid => 'This link is no longer valid. Ask the owner to create a new one.';
  @override
  String get joinOwn => 'This is your own link - send it to your helper.';
  @override
  String get joinUnavailable => 'Could not join: no connection to the server. Open the link again.';
  @override
  String get accountSection => 'Account';
  @override
  String get accountSignedInVia => 'Signed in with Google';
  @override
  String accountSignedInMail(String email) => 'Signed in: $email. Data is syncing.';
  @override
  String get accountSignOut => 'Sign out';
  @override
  String get accountSignOutTitle => 'Sign out?';
  @override
  String get accountSignOutText =>
      'Apiary data stays on this device. Next you can sign in again or continue without signing in.';
  @override
  String get accountGuest => 'You are not signed in - data is only on this device.';
  @override
  String get accountDelete => 'Delete account and all data';
  @override
  String get accountDeleteTitle => 'Delete account?';
  @override
  String get accountDeleteText =>
      'This permanently deletes your account, all apiaries, hives, inspections, notes, stock, '
      'finances, stock photos and nightly copies - on the server and on this phone, as well as '
      'the backups on the phone. Your helpers lose access. Records you made as a helper in '
      'other people\'s apiaries stay with their owners.';
  @override
  String get accountDeleteContinue => 'Next';
  @override
  String get accountDeleteFinalTitle => 'Really delete?';
  @override
  String get accountDeleteFinalText => 'This cannot be undone. To confirm, type the word DELETE.';
  @override
  String get accountDeleteWord => 'DELETE';
  @override
  String get accountDeleting => 'Deleting…';
  @override
  String get accountDeleted => 'The account and all data have been deleted';
  @override
  String accountDeleteFailed(String details) => 'Could not delete: $details';
  @override
  String get privacyPolicy => 'Privacy policy';
  @override
  String get privacySection => 'Privacy';
  @override
  String get privacySoon => 'The privacy policy text will appear here soon.';

  // ---- Загальне ----
  @override
  String get close => 'Close';

  // ---- Фото складу ----
  @override
  String get photoOpen => 'Open photo';
  @override
  String photoFailed(String details) => 'Could not get the photo: $details';

  // ---- Резервні копії ----
  @override
  String get backupsSection => 'Backups';
  @override
  String get backupsHint => 'A copy of the data is made automatically every 6 hours and kept on this '
      'phone for 2 days. Photos are not included - they stay on the phone.';
  @override
  String backupsLast(String when) => 'Last copy: $when';
  @override
  String get backupsNone => 'No copies yet';
  @override
  String get backupNow => 'Make a copy now';
  @override
  String get backupMade => 'Copy made';
  @override
  String backupFailed(String details) => 'Could not make a copy: $details';
  @override
  String get backupKindAuto => 'automatic';
  @override
  String get backupKindManual => 'made manually';
  @override
  String get backupKindBeforeRestore => 'state before restore';
  @override
  String get backupRestore => 'Restore';
  @override
  String get backupRestoreTitle => 'Restore data from the copy?';
  @override
  String backupRestoreText(String when) =>
      'The data on this phone will be replaced with the copy from $when. The current state is '
      'saved as a separate copy first - the restore can be undone.';
  @override
  String get backupRestored => 'Data restored from the copy';
  @override
  String get backupUndone => 'The data from before the restore is back';
  @override
  String backupRestoreFailed(String details) => 'Could not restore: $details';
  @override
  String get backupErrNoSpace => 'the phone is out of storage.';
  @override
  String get backupErrNoAccess => 'no access to the phone storage.';
  @override
  String get backupErrOther => 'please try again. If it happens again, write to Feedback.';
  @override
  String get backupSaveToFile => 'Save to file';
  @override
  String get backupSaveDialog => 'Save backup';
  @override
  String get backupShare => 'Share';
  @override
  String get backupSaved => 'Copy saved to file';
  @override
  String get backupSaveCancelled => 'Saving cancelled';
  @override
  String backupSaveFailed(String details) => 'Could not save the file: $details';
  @override
  String get undo => 'Undo';
  @override
  String get cancel => 'Cancel';

  @override
  String fileSize(int bytes) {
    if (bytes < 1024 * 1024) return '${(bytes / 1024).ceil()} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  // ---- Помічники й запрошення ----
  @override
  String get helpersTitle => 'Helpers';
  @override
  String get addHelper => 'Invite a helper';
  @override
  String get helperLogin => 'User login';
  @override
  String get helperLoginHint => 'Google email, e.g. john@gmail.com';
  @override
  String get accessAll => 'To all apiaries';
  @override
  String get accessOne => 'Only to this apiary';
  @override
  String get accessStock => 'Also stock and finances';
  @override
  String get chooseApiary => 'Choose an apiary';
  @override
  String get sendInvite => 'Send invitation';
  @override
  String inviteSent(String email) => 'Invitation sent: $email';
  @override
  String inviteNoSuchUser(String email) =>
      '$email is not in Vulyk yet. Ask them to sign in to the app with Google first, '
      'then invite them again.';
  @override
  String get inviteInvalidEmail => 'Enter a Google email, e.g. john@gmail.com';
  @override
  String get inviteSelf => 'This is your own email';
  @override
  String inviteAlready(String email) => '$email already has this access';
  @override
  String inviteNeedsStock(String email) =>
      '$email already has access to the apiaries - turn on stock and finances in the helpers list below';
  @override
  String inviteAlreadyPending(String email) => 'An invitation for $email has already been sent and is waiting for a reply';
  @override
  String inviteFailed(String details) => 'Could not send the invitation: $details';
  @override
  String get sharingUnavailable =>
      'You can invite a helper once sync is set up and you are signed in with Google.';
  @override
  String get helpersNone => 'No helpers yet';
  @override
  String get helperAllApiaries => 'all apiaries';
  @override
  String get helperWithStock => 'stock and finances';
  @override
  String get revokeAccess => 'Revoke access';
  @override
  String get revokeTitle => 'Revoke access?';
  @override
  String revokeText(String email) =>
      '$email will no longer see these apiaries. What the helper has already recorded stays.';
  @override
  String get invitesSentTitle => 'Waiting for a reply';
  @override
  String get inviteCancel => 'Cancel invitation';
  @override
  String get invitationsTitle => 'Invitations';
  @override
  String invitationFrom(String who) => 'From: $who';
  @override
  String invitationApiaries(String names) => 'Apiaries: $names';
  @override
  String get invitationAllApiaries => 'All apiaries';
  @override
  String get invitationWithStock => 'together with stock and finances';
  @override
  String get accept => 'Accept';
  @override
  String get decline => 'Decline';
  @override
  String invitesMail(int n) => 'You are invited as a helper: ${_n(n, 'invitation', 'invitations')}';
  @override
  String get inviteAccepted =>
      'Invitation accepted - the apiaries will appear in "My apiaries" after sync';
  @override
  String get inviteDeclined => 'Invitation declined';
  @override
  String get invitationsNone => 'No invitations';

  // ---- Помічник «Пасічник» ----
  @override
  String get assistantTitle => 'Beekeeper';
  @override
  String get assistantOpen => 'Talk to the beekeeper';
  @override
  String get assistantHint => 'Write what to do: "open stock", "record an inspection of hive 5"…';
  @override
  String get assistantGreeting => 'I will help with the app: open what you need, find hives, record an inspection, a stock arrival or an expense. What should I do?';
  @override
  String get assistantSend => 'Send';
  @override
  String get assistantNewChat => 'New conversation';
  @override
  String get assistantConversations => 'Conversations';
  @override
  String get assistantConvUntitled => 'New conversation';
  @override
  String get assistantConvEmpty => 'This conversation is still empty';
  @override
  String get assistantConvDelete => 'Delete the conversation?';
  @override
  String get assistantConvDeleteText => 'The conversation disappears together with the replies. What was recorded in the apiary stays.';
  @override
  String get assistantCopy => 'Copy';
  @override
  String get assistantCopied => 'Copied';
  @override
  String get assistantOffline => 'No connection - I will send it as soon as there is one';
  @override
  String get assistantWaiting => 'waiting for internet';
  @override
  String get assistantSending => 'sending…';
  @override
  String get assistantFailed => 'not sent';
  @override
  String get assistantRetry => 'Retry';
  @override
  String get assistantDelete => 'Delete';
  @override
  String assistantThinking(String who) => '$who is thinking…';
  @override
  String get assistantCardTitle => 'Record it like this?';
  @override
  String get assistantYes => 'Yes';
  @override
  String get assistantNo => 'No';
  @override
  String get assistantSaved => 'Recorded';
  @override
  String get assistantRejected => 'Not recorded';
  @override
  String get assistantUndo => 'Undo';
  @override
  String get assistantUndone => 'Undone';
  @override
  String assistantOpenTarget(String what) => 'Open: $what';
  @override
  String get assistantUnauthorized => 'Sign in with Google in Settings to use the assistant';
  @override
  String get assistantLimit => 'Daily assistant limit reached. Try again tomorrow';
  @override
  String get assistantServerError => 'The assistant server did not respond properly';
  @override
  String get assistantTimedOut => 'The server took too long to answer';
  @override
  String get assistantRetrying => 'server too slow, will retry';
  @override
  String get assistantDemo => 'Demo mode: the assistant server is not connected';
  @override
  String get assistantBear => 'Little Bear';
  @override
  String get assistantBeekeeper => 'Beekeeper';
  @override
  String get assistantBearHint => 'Fast - for simple things';
  @override
  String get assistantBeekeeperHint => 'More experienced - understands complex requests better';
  @override
  String get assistantClose => 'Close';
  @override
  String assistantContextPin(String screen) => 'Talk about "$screen"';
  @override
  String get assistantBearAcc => 'Little Bear';
  @override
  String get assistantBeekeeperAcc => 'Beekeeper';
  @override
  String get assistantRoboAcc => 'Robo-Beekeeper';
  @override
  String get assistantRoboLocked =>
      'Turns on by itself when the Beekeeper could not cope, and turns off when the task is simple';
  @override
  String get assistantBeekeeperLocked =>
      'Turns on by itself when the Little Bear could not cope, and turns off when the task is simple';
  @override
  String get assistantRobo => 'Robo-Beekeeper';
  @override
  String get assistantRoboHint => 'The smartest and most expensive - for the hardest tasks';
  @override
  String assistantRouted(String who) => 'This is a simple question - switching to $who';
  @override
  String assistantEscalated(String from, String to) =>
      '$from could not cope with this question - switching to $to';
  @override
  String get assistantWhoHelps => 'Who helps';
  @override
  String get assistantNotHeard => 'Did not catch that - try again';
  @override
  String get assistantMicHold => 'Tap and speak';
  @override
  String get assistantListening => 'Listening… Tap the microphone again to finish';
  @override
  String get assistantMicExplainTitle => 'Microphone for the beekeeper';
  @override
  String get assistantMicExplain =>
      'To talk to the beekeeper by voice, the app needs microphone permission. It only listens while you hold the microphone button. The phone will now ask for permission.';
  @override
  String get assistantMicExplainOk => 'Got it';
  @override
  String assistantVoiceModel(int mb) =>
      'To speak without internet, download the voice model once (~$mb MB, preferably over Wi-Fi).';
  @override
  String get assistantVoiceDownload => 'Download';
  @override
  String assistantVoiceDownloading(int percent) => 'Downloading the voice model: $percent%';
  @override
  String get assistantVoiceReady => 'The voice model is ready - hold the button and speak';
  @override
  String get assistantVoiceOffline =>
      'Voice recognition is unavailable without internet: the voice model has not been downloaded yet. Type instead, or download the model when you have Wi-Fi.';
  @override
  String get assistantVoiceUnavailable => 'Voice input is not available on this phone';
  @override
  String get assistantNoMic =>
      'No microphone permission (Phone settings → Apps → Vulyk → Permissions)';
  @override
  String get assistantNoUkVoice =>
      'The phone\'s text-to-speech has no Ukrainian voice - replies will not be read aloud';
  @override
  String get assistantSection => 'AI assistant (Little Bear and Beekeeper)';
  @override
  String get assistantSpeakSetting => 'Read replies aloud';

  // ---- Дата й час ----
  @override
  String todayAt(String hm) => 'today $hm';

  // ---- База даних ----
  @override
  String get startupErrorTitle => 'Could not open the apiary data';
  @override
  String get startupErrorHint =>
      'Possible reasons: the app is already running in another window, the disk is full, '
      'or the data file is damaged. Close other copies of the app and try again.';
  @override
  String get startupOpening => 'Opening…';
  @override
  String get retry => 'Try again';
  @override
  String dbTooNew(int found, int supported) =>
      'The data was saved by a newer version of the app (database version $found, this version '
      'supports up to $supported). Please update the app.';

  // ---- Мова ----
  @override
  String get languageName => 'English';
  @override
  String get languageFlag => '🇬🇧';

  // ---- Спільні діалоги й кнопки ----
  @override
  String get menu => 'Menu';
  @override
  String get requiredCharacteristic => 'This one is always there';
  @override
  String get confirmTitle => 'Confirmation';
  @override
  String get delete => 'Delete';
  @override
  String get ok => 'OK';
  @override
  String get save => 'Save';
  @override
  String get iconHive => 'Hive icon';
  @override
  String get iconObstacle => 'Obstacle icon';
  @override
  String get iconChoose => 'Choose an icon';
  @override
  String get iconDefault => 'Default';
  @override
  String get hives => 'Hives';
  @override
  String get obstacles => 'Obstacles';
  @override
  String get colorChoose => 'Choose a color';
  @override
  String get colorDefault => 'Default';
  @override
  String get undoDelete => 'Undo';
  @override
  List<String> get objectColorNames =>
      const ['Honey orange', 'Amber yellow', 'Terracotta', 'Raspberry red', 'Pink', 'Purple', 'Mustard', 'Coral', 'Burgundy', 'Peach'];
  @override
  String get colorHiveDefault => 'Honey orange';
  @override
  String get colorObstacleDefault => 'Stone beige';
  @override
  String get colorOwn => 'Custom color';

  // ---- Вибір «синя / червона пігулка» ----
  @override
  String get pillBlueLabel => 'The blue pill';
  @override
  String get pillBlueText => ' - I will show you how deep the rabbit hole goes (';
  @override
  String get pillRedLabel => 'the red one';
  @override
  String get pillRedText => ' - you are the master of your life (';
  @override
  String get pillBlueDefault => 'continue';
  @override
  String get pillRedDefault => 'finish the tutorial';
  @override
  String get pillBlueDesc => 'I will show you how deep the rabbit hole goes - ';
  @override
  String get pillRedDesc => 'you are the master of your life, ';
  @override
  String get pillRedTitle => 'The red pill';
  @override
  String get myApiaries => 'My apiaries';
  @override
  String get pillLead => 'Colleague, I offer you a choice. ';
  @override
  String get pillNoTutorial => 'no tutorial';
  @override
  String get pillTakeTutorial => 'take the tutorial';
  @override
  String get pillBlue => 'Blue';
  @override
  String get pillRed => 'Red';

  // ---- Панель характеристик ----
  @override
  String get hive => 'Hive';
  @override
  String get obstacle => 'Obstacle';
  @override
  String obstacleOf(String v) => 'Obstacle - $v';
  @override
  String get color => 'Color';
  @override
  String get inspect => 'Inspect';
  @override
  String get noChanges => 'No changes';
  @override
  String get characteristics => 'Readings';
  @override
  String get notes => 'Notes';
  @override
  String get qrCode => 'QR code';
  @override
  String get panelNextVisit => 'Next inspection';
  @override
  String get panelLastVisit => 'Last inspection';
  @override
  String get panelQueen => 'Queen';
  @override
  String get panelAddParams => 'What to record';
  @override
  String panelInDays(int n) => 'in $n d';
  @override
  String get daysShort => 'days';
  @override
  String get roundNotSet => 'Apiary round interval not set. Tap to set it';
  @override
  String roundDaysLeft(int n) => 'Apiary round in $n d';

  // ---- Голосовий ввід у полях ----
  @override
  String voiceModelOnce(int mb) => 'Download voice · $mb MB';
  @override
  String get voiceDownloadNoNet => 'No connection. Tap to resume';
  @override
  String get voiceDownloadNoSpace => 'Free up 600 MB on the phone and tap again';
  @override
  String get voiceDownloadBusy => 'The voice is already downloading';
  @override
  String voiceHintFirst(int mb) =>
      'No need to type - tap the microphone and speak. The first time, the voice downloads ($mb MB, preferably over Wi-Fi).';
  @override
  String get voicePreparing => 'Preparing recognition…';
  @override
  String get voiceNoMic => 'No microphone permission (Phone settings → Permissions)';
  @override
  String get voiceModelBroken => 'The voice model is damaged - download it again';
  @override
  String get voiceTryAgain => 'That did not work. Check free space (450 MB) and tap again';
  @override
  String voiceUnavailable(String details) => 'Voice input unavailable: $details';
  @override
  String get voiceModelReady => 'The model is ready - tap the microphone and speak';
  @override
  String get voiceDownloadPaused => 'Download stopped - it will resume next time';
  @override
  String voiceDownloadFailed(String details) => 'Could not download the model: $details';
  @override
  String voiceRecognitionError(String details) => 'Recognition error: $details';
  @override
  String voiceNotNumber(String spoken) => 'Not a number: "$spoken"';
  @override
  String get voiceSpeak => 'Speak…';
  @override
  String get voiceUnpacking => 'Unpacking the model…';
  @override
  String voiceDownloading(int percent) => 'Downloading the voice model: $percent%';
  @override
  String get voiceTapSay => 'Tap and speak';
  @override
  String get voiceTapSayNumber => 'Tap and say a number';
  @override
  String get voiceStop => 'Stop';
  @override
  String get voiceHint => 'No need to type - tap the microphone and speak.';
  @override
  String get voiceHintOk => 'Got it';

  // ---- Меню навігації ----
  @override
  String get qrHiveNotFound => 'Hive not found';
  @override
  String get qrNotBound => 'This QR code is not linked to any hive yet.';
  @override
  String qrBindAsk(String why, String code) => '$why\n\nCode: $code\n\nLink it to a hive now?';
  @override
  String get qrBindToHive => 'Link to a hive';
  @override
  String get qrCreateApiaryFirst => 'First create an apiary and hives on the map.';
  @override
  String get stock => 'Stock';
  @override
  String get finances => 'Finances';
  @override
  String get history => 'History';
  @override
  String get tutorial => 'Tutorial';
  @override
  String get feedbackTitle => 'Feedback';
  @override
  List<String> get guideStock => const [
        'Here you see how much of everything you have.',
        '"Time to buy" - this one is running low.',
        'Bought more? Tap "Received".',
        'Enter 10 pcs in the "Quantity" field.',
        'Tap "Save".',
        'Recorded! The balance went up.',
        'Used some? Tap "Write off".',
        'Enter 5 pcs in the "Quantity" field.',
        'Tap "Write off".',
        'That is the whole stock: in - "Received", out - "Write off".',
      ];
  @override
  List<String> get guideQr => const [
        'A QR label opens a hive\'s inspection in a second.',
        '[Red] outline - no code yet, green - has one.',
        'Tap [“Generate”].',
        'Labels are ready! [“Print”] or “Save PDF”.',
        'Stick the labels on the hives.',
        'Then “QR code” → [“Link”]: scan and tap the hive.',
        'During rounds - [“Scan”] and point the camera at a label.',
      ];
  @override
  List<String> get guideFinance => const [
        'Bought foundation? Tap "Record an expense".',
        'Enter 500 in the "Amount" field.',
        'What for? Pick "Foundation".',
        'Tap "Save".',
        'Here is what you earned, spent and have left.',
        'No need to type: an expense has "Say it" and "Scan a receipt".',
        'Sold honey? Then "Record income".',
      ];
  @override
  String get queenPresent => 'Queen present';
  @override
  String get queenAbsent => 'No queen';
  @override
  String get continueAction => 'Continue';
  @override
  String get nextAction => 'Next';
  @override
  String get introAppTagline => 'An app for beekeepers';
  @override
  String get introAppQuestion => "What's inside?";
  @override
  String get introTileMap => 'Map';
  @override
  String get introTileMapText => 'Place hives on the apiary map.';
  @override
  String get introTileVisits => 'Inspections';
  @override
  String get introTileVisitsText => 'Log inspections and write down everything you need about a hive.';
  @override
  String get introTileModules => 'Stock and finances';
  @override
  String get introAppSlogan => 'Fewest taps - most value.';
  @override
  String get introTitle => 'Getting started';
  @override
  String get introAppModulesLead => 'Separate parts of the app: switch between them at the bottom of the screen. Hide what you do not need in settings.';
  @override
  String get navMenu => 'Navigation menu';
  @override
  String get navOtherFunctions => 'Other functions';
  @override
  String get scan => 'Scan';
  @override
  String get generate => 'Generate';
  @override
  String get qrBindRow => 'Link';

  // ---- Головний екран ----
  @override
  String get signInFailed => 'Could not sign in. Check the internet and try again.';
  @override
  String get whatsNew => 'What\'s new';
  @override
  String get start => 'Start';
  @override
  String get partRounds => 'Hives';
  @override
  String get partRoundsDesc => 'Apiary map, hive inspections, QR codes';
  @override
  String get partStockDesc => 'What you have, what to buy, receipts and write-offs';
  @override
  String get partFinDesc => 'Expenses, income, accounts, receipts';
  @override
  String get partChoiceTitle => 'What are we doing today?';
  @override
  String get partChoiceHint => 'You can switch at any time - at the bottom of the screen';
  @override
  String get dataOnlyHere => 'Your data is only on this phone';
  @override
  String get dueToday => 'Inspect today';
  @override
  String get myApiary => 'My apiary';
  @override
  String get feedbackReplied => 'The developer replied to your feedback';
  @override
  String dueTodayCount(int n) => 'Inspect today: $n';

  // ---- Мої пасіки ----
  @override
  String get apiaryListHello =>
      'Well hello, newbie, sting me a bee! Where is your apiary? That will not do... Tap ';
  @override
  String get createMapQuoted => '"+"';
  @override
  String get deleteApiaryTitle => 'Delete the apiary?';
  @override
  String deleteApiaryText(String name) =>
      'The apiary "$name" will be deleted together with all hives, obstacles and records. This cannot be undone.';
  @override
  String apiaryDeleted(String name) => 'Apiary "$name" deleted';
  @override
  String get noApiariesYet => 'No apiaries yet.';
  @override
  String get createMapButton => 'Add map';
  @override
  String get open => 'Open';

  // ---- Шаблони ----
  @override
  String get templateRename => 'Rename template';
  @override
  String get apiaryRename => 'Rename apiary';
  @override
  String templateDeleted(String name) => 'Template "$name" deleted';
  @override
  String get templates => 'Templates';
  @override
  String get noTemplatesYet => 'No templates yet.';
  @override
  String get templateCreate => 'Create a template';
  @override
  String get rename => 'Rename';

  // ---- Перші підказки ----
  @override
  String get editing => 'Editing';
  @override
  String get stockIn => 'Arrival';
  @override
  String get stocktake => 'Stocktaking';
  @override
  String get skip => 'Skip';

  // ---- Нотатки вулика ----
  @override
  String get today => 'Today';
  @override
  String get yesterday => 'Yesterday';
  @override
  String get noteDeleted => 'Note deleted';
  @override
  String get noteAdd => '+ Note';
  @override
  String get all => 'All';
  @override
  String get notesNone => 'No notes yet.\nWrite down what you noticed at the hive.';
  @override
  String get notesNoneWithLabel => 'No notes with this label.';
  @override
  String get actions => 'Actions';
  @override
  String get edit => 'Edit';
  @override
  String get labelNew => 'New label';
  @override
  String get labelDelete => 'Delete label';
  @override
  String get label => 'Label';
  @override
  String labelExists(String name) => 'The label "$name" already exists.';
  @override
  String get labelDeleteTitle => 'Delete the label?';
  @override
  String get labelDeleteText => 'Notes with this label stay, but without the label.';
  @override
  String get noteEmpty => 'Write the note text.';
  @override
  String get noteNew => 'New note';
  @override
  String get note => 'Note';
  @override
  String get noteHint => 'What you noticed at the hive';
  @override
  String get date => 'Date';
  @override
  String get noLabel => 'No label';
  @override
  String get labelAdd => '+ Label';
  @override
  String get labelHoldHint => 'Hold a label to rename or delete it.';

  // ---- Історія ----
  @override
  String get apiaryReportExcel => 'Apiary report (Excel)';
  @override
  String get noCharacteristicsYet => 'No readings yet.';
  @override
  String get noStockItemsYet => 'No items in stock yet.\nAdd the first one: "Stock", the yellow "+".';
  @override
  String get noArrivalYet => 'No arrivals yet';
  @override
  String balance(String amount) => 'Balance: $amount';
  @override
  String get recordCancelTitle => 'Cancel the record?';
  @override
  String recordCancelText(String title, String date) =>
      '"$title" from $date will be marked as cancelled, and the balance goes back. The record stays in the history.';
  @override
  String get recordCancel => 'Cancel record';
  @override
  String get currency => 'UAH';
  @override
  String get cancelledMark => 'cancelled';
  @override
  String becameAmount(String amount) => 'now: $amount';
  @override
  String historyOf(String name) => 'History: $name';
  @override
  String get stockHistoryEmpty =>
      'No records yet.\nRecords appear after an arrival, write-off or stocktaking.';
  @override
  String get filterObject => 'Filter: object';
  @override
  String get allObjects => 'All objects';
  @override
  String objectOf(String name) => 'Object: $name';
  @override
  String get clearFilter => 'Clear filter';
  @override
  String paramHistoryEmpty(bool scoped) =>
      'No records for this reading${scoped ? ' for this object' : ''} yet.\nRecords appear after the "Inspect" button on the map.';
  @override
  String get assistantExportSave => 'Save';
  @override
  String get assistantExportShare => 'Share';
  @override
  String assistantExportFile(int sheets) {
    final n = sheets;
    return 'Excel file: ${n == 1 ? "1 sheet" : "$n sheets"}';
  }
  @override
  String get assistantExportEmpty => 'Nothing to export';
  @override
  String get receiptCaptured => 'Receipt captured';
  @override
  String get finItemsToggle => 'Items (for stock)';
  @override
  String get finItemsShort => 'Items';
  @override
  String get tutorialResetButton => 'Reset tutorial';
  @override
  String get tutorialResetAsk => 'Reset the tutorial?';
  @override
  String get tutorialResetAskText => 'The introduction and lessons will start over. Your data won\'t change. The app will close - open it again.';
  @override
  String get tutorialResetConfirm => 'Reset';
  @override
  String get tutorialResetDone => 'Tutorial reset. The app will close. Open it again and everything starts as for the first time.';
  @override
  List<String> get guideApiaries => const [
        'All your apiaries are here. Tap a map to open it.',
        '"Edit" under the map: name, inspection days, report, delete.',
        'Not working alone? Invite a helper here.',
        'A new apiary is the yellow "+".',
        'All sections are in the menu at the top.',
      ];
  @override
  List<String> get guideAssistant => const [
        'Write like to a person: “open the map”, “record an inspection of hive 5”.',
        'Hold the [microphone] and speak.',
        'Here you choose [who helps].',
        '[“Conversations”] - chat history.',
        '[This icon] - a new chat.',
        'I record only with your approval - “Yes / No”.',
      ];
  @override
  List<String> get guideSettings => const [
        'I can remind you about inspections. Open the menu.',
        'Pick "Settings".',
        'Now "General".',
        'Tap "Notifications".',
        'Turn on "Inspection notifications".',
        'Here is the morning reminder time.',
        'And here are the days.',
        'Tap "Save".',
        'Done! You will not forget an inspection now.',
      ];
  @override
  List<String> get guideFeedback => const [
        'Write to the developer: what\'s wrong, what\'s missing.',
        'The [paper plane] sends your message, and the reply arrives in the chat.',
        'Write feedback - help make our app better.',
      ];

  // ---- QR-коди ----
  @override
  String get qrRegenTitle => 'Regenerate the codes?';
  @override
  String qrRegenText(int replacing, int selected) =>
      '$replacing of the $selected selected hives already have a code. They will get new codes, and the old labels will stop working.';
  @override
  String get qrRegen => 'Regenerate';
  @override
  String qrCodesOf(String name) => 'QR codes: $name';
  @override
  String get qrNoHives => 'There are no hives in this apiary yet';
  @override
  String qrLegend(int withCode, int hives) =>
      'Red ring - selected, no code · green - already has a code ($withCode of $hives)';
  @override
  String get qrAllWithoutCode => 'All without a code';
  @override
  String get qrCreating => 'Creating…';
  @override
  String qrGenerateN(int n) => 'Generate ($n)';
  @override
  String printFailed(String details) =>
      'Could not open printing: $details\n\nSave the PDF and print it.';
  @override
  String qrLabelsN(int n) => 'Labels ($n)';
  @override
  String get print => 'Print';
  @override
  String get pleaseWait => 'Please wait…';
  @override
  String get savePdf => 'Save PDF';
  @override
  String get qrManual => 'Enter the code (link) manually';
  @override
  String get qrFound => 'QR code found - hold the camera still';
  @override
  String get qrReceiptHint => 'Lay the receipt flat on a contrasting background and tap "Shoot"';
  @override
  String get qrHint => 'Point the camera at the hive QR code and hold it for a second or two';
  @override
  String get scanReceipt => 'Scan receipt';
  @override
  String get shoot => 'Shoot';
  @override
  String get shootHold => 'Hold the receipt still';
  @override
  @override
  String get fromGallery => 'From the gallery';
  @override
  String get qrEnterManually => 'Enter the code manually';

  // ---- Карта пасіки ----
  @override
  String get lessonExit => 'End the lesson';
  @override
  String get lessonExitHint => 'You can end the lesson any time';
  @override
  String get lessonExitAsk => 'Leave the lesson?';
  @override
  String get lessonExitAskText => 'Your progress will be saved.';
  @override
  String get lessonStay => 'Stay';
  @override
  String get lessonLeave => 'Leave';
  @override
  String get lessonKeepApiaryAsk => 'Keep this apiary?';
  @override
  String get lessonKeepApiaryText => 'It will appear in “My apiaries”.';
  @override
  String get lessonKeepApiaryYes => 'Yes, keep it';
  @override
  String get lessonKeepTemplateAsk => 'Save this template?';
  @override
  String get lessonKeepTemplateText => 'You will find it in “Templates”.';
  @override
  String get answerNo => 'No';
  @override
  String get mapTapPlusA => 'Tap ';
  @override
  String get mapTapPlusB => ' and pick what to place.';
  @override
  String get mapNoHivesA => 'The apiary is empty. Tap ';
  @override
  String get editingQuoted => '"Edit"';
  @override
  String get mapNoHivesB => '.';
  @override
  String get mapTapAnywhere => 'Tap the map where the hive will stand.';
  @override
  String get mapConfirmA => 'The hive is in place! Tap ';
  @override
  String get mapNoRest => 'No time to rest - ';
  @override
  String get mapNoRestTap => 'tap the hive';
  @override
  String quoted(String s) => '"$s"';
  @override
  String get mapScrollDown => 'This is the hive card: everything you need for an inspection. Tap ';
  @override
  String get mapDoInspect => '«Inspect»';
  @override
  String get mapTapHiveToBind => 'Tap the hive to link the code to';
  @override
  String get mapCellHasOther => 'There is already another object here';
  @override
  String get mapTemplateEmpty => 'The template is empty';
  @override
  String get mapCellBusy => 'The cell is occupied';
  @override
  String mapPlaceTemplate(String name) => 'Tap the field to place "$name"';
  @override
  String mapGroupN(int n) => 'Group ($n)';
  @override
  String get mapChooseHive => 'Tap a hive to move or remove it';
  @override
  String get mapTemplatesCreatedA => 'I have already prepared two templates - ';
  @override
  String get and => ' and ';
  @override
  String get mapTemplatesCreatedB => '. Choose ';
  @override
  String get mapChooseTemplate => 'Choose a template';
  @override
  String get mapNoTemplate => 'No templates yet.';
  @override
  String get mapNoRoomRotate => 'No room to rotate';
  @override
  String get mapGroupDeleted => 'Group of objects deleted';
  @override
  String get mapObjectDeleted => 'Object deleted';
  @override
  String get mapTemplateDeleted => 'Template deleted';
  @override
  String get mapRenameObject => 'Rename the object';
  @override
  String get mapLinkParamFirst => 'First link at least one reading';
  @override
  String get notWrittenOff => 'Not written off';
  @override
  String get mapVisitMarked => 'Inspection marked: today';
  @override
  String get mapAllInspected => 'All hives are inspected for today';
  @override
  String get mapRoundDone => 'Round finished';
  @override
  String get mapNextHive => 'Next hive';
  @override
  String qrNotBoundCode(String why, String code) => '$why\n\nCode: $code';
  @override
  String get mapNoMoreOverdue => 'There are no more overdue inspections.';
  @override
  String get done => 'Done';
  @override
  String get daysToRound => 'Days until the round';
  @override
  String get mapAllHaveQr => 'All hives in this apiary already have QR codes.';
  @override
  String get qrCodes => 'QR codes';
  @override
  String get qrInUse => 'The code is already in use';
  @override
  String qrMoveTo(String other, String apiary, String name) =>
      'This QR code is linked to "$other" (apiary "$apiary"). Move it to "$name"?';
  @override
  String qrMoveHere(String other, String apiary) =>
      'This QR code is linked to "$other" (apiary "$apiary"). Move it to this hive?';
  @override
  String get move => 'Move';
  @override
  String qrNumber(String n) => 'QR code No. $n';
  @override
  String get qrOfHive => 'Hive QR code';
  @override
  String get qrOther => 'Another code';
  @override
  String get qrUnlink => 'Unlink';
  @override
  String get qrForHive => 'QR code for the hive';
  @override
  String get qrLinked => 'QR code linked';
  @override
  String get scanHive => 'Scan a hive';
  @override
  String qrNotBoundHowTo(String why, String code) =>
      '$why\n\nCode: $code\n\nTo link it: menu ☰ → "QR code".';
  @override
  String get qrHiveHasCode => 'The hive already has a code';
  @override
  String get qrReplaceAsk => 'Replace this hive\'s current QR code with the scanned one?';
  @override
  String get replace => 'Replace';
  @override
  String get apiarySettings => 'Set up inspections';
  @override
  String get back => 'Back';
  @override
  String get mapFinishAdding => 'Finish adding';
  @override
  String get mapAddObject => 'Add an object';
  @override
  String get properties => 'Properties';
  @override
  String get rotate => 'Rotate';

  // ---- Склад ----
  @override
  String stockItemDeleted(String name) => 'Item "$name" deleted';
  @override
  String byRecords(String amount) => 'On record: $amount';
  @override
  String get stockNothingFound => 'Nothing found';
  @override
  String get stockNoItems => 'No items in stock yet.';
  @override
  String get stockItemAdd => 'Add an item';
  @override
  String get writeOff => 'Write off';
  @override
  String get recount => 'Recount';
  @override
  String get timeToBuyShort => 'Time to buy';
  @override
  String get enterName => 'Enter a name';
  @override
  String get enterUnit => 'Enter a unit';
  @override
  String get stockMinBad => 'The minimum level must be a number, 0 or more';
  @override
  String get stockItem => 'Item';
  @override
  String get stockItemNew => 'New item';
  @override
  String get name => 'Name';
  @override
  String get unit => 'Unit';
  @override
  String get unitOther => 'other…';
  @override
  String get unitOwn => 'Custom unit';
  @override
  String get stockMin => 'Minimum level';
  @override
  String get stockMinHelper => 'When it gets there - "time to buy"';
  @override
  String get quantity => 'Quantity';
  @override
  String get takePhoto => 'Take a photo';
  @override
  String get choosePhoto => 'Choose a photo';
  @override
  String get removePhoto => 'Remove photo';
  @override
  String get stockEnterActual => 'Enter the actual quantity (0 or more)';
  @override
  String get stockEnterQty => 'Enter a quantity greater than 0';
  @override
  String wholeFor(String unit) => 'Enter a whole number for "$unit"';
  @override
  String stockMaxWriteOff(String amount) => 'You can write off at most $amount';
  @override
  String get writeOffNoun => 'Write-off';
  @override
  String get dateColon => 'Date: ';
  @override
  String get actualQuantity => 'Actual quantity';
  @override
  String get totalCostDefault0 => 'Total cost (default 0)';
  @override
  String unitPrice(String price) => 'Unit price: $price';
  @override
  String get commentOptional => 'Comment (optional)';

  // ---- Фінанси ----
  @override
  String get finFromStock => 'Entered in stock';
  @override
  List<String> get monthNames =>
      const ['', 'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  @override
  String get noCategory => 'No category';
  @override
  String finEntryText(String name, bool expense, String amount, String rest) =>
      '$name · ${expense ? 'expense' : 'income'} $amount\n$rest';
  @override
  String get finFromStockNote =>
      '\n\nThe arrival was entered in stock. Cancelling it here cancels it in stock too.';
  @override
  String get finBoughtTitle => 'Bought:';
  @override
  String get finLinesNote => '\n\nCancelling also cancels this operation\'s arrivals in stock.';
  @override
  String get finCancelledNote => '\n\nThis record is cancelled.';
  @override
  String get record => 'Record';
  @override
  String get notCancelled => 'Not cancelled';
  @override
  String get finEditRecord => 'Edit the record';
  @override
  String get category => 'Category';
  @override
  String get periodDay => 'Day';
  @override
  String get periodWeek => 'Week';
  @override
  String get periodMonth => 'Month';
  @override
  String get periodYear => 'Year';
  @override
  String get periodCustom => 'Period';
  @override
  String finOperationsOf(String title) => 'Operations · $title';
  @override
  String get finAllOperations => 'All operations';
  @override
  String get expenses => 'Expenses';
  @override
  String get income => 'Income';
  @override
  String get incomes => 'Income';
  @override
  String get earlier => 'Earlier';
  @override
  String get later => 'Later';
  @override
  String get finNothingInPeriod => 'Nothing in this period';
  @override
  String get finStats => 'Statistics';
  @override
  String get finProfit => 'Profit';
  @override
  String get finLossOne => 'Loss';
  @override
  String finShareOfIncome(int percent) => '$percent% of income';
  @override
  String get finHome => 'Home';
  @override
  String get finCategories => 'Categories';
  @override
  String get finOps => 'Operations';
  @override
  String get finAccounts => 'Accounts';
  @override
  String get finPickAccountHint => 'Choose an account';
  @override
  String get finChooseAccountHint => 'Choose the account for this entry.';
  @override
  String get finAccount => 'Account';
  @override
  String get finAccountNew => 'New account';
  @override
  String get finAccountsTotal => 'Total money';
  @override
  String get finTransferDeleteText => 'Delete the transfer? Account balances return to what they were.';
  @override
  String get finRateNote => 'at the NBU rate';
  @override
  String get finCurrency => 'Currency';
  @override
  String finAccountAmount(String currency) => 'Amount in $currency';
  @override
  String finTransferTo(String currency) => 'Credited, $currency';
  @override
  String get finImport => 'Import from Excel';
  @override
  String get finImportHint => 'Pick an .xlsx file with expense, income and transfer sheets (the Ukrainian sheet names are expected). Accounts and categories from the file are created automatically. Balances start from zero: afterwards correct an account amount if it differs.';
  @override
  String get finImportPick => 'Choose file';
  @override
  String get finImportStart => 'Import';
  @override
  String get finImportBad => 'Could not read the file';
  @override
  String get finImportEmpty => 'The file has no operations';
  @override
  String get finImportNewAccounts => 'New accounts';
  @override
  String get finImportNewCategories => 'New categories';
  @override
  String finImportFound(int expenses, int incomes, int transfers, int skipped) => 'Expenses: $expenses\nIncome: $incomes\nTransfers: $transfers\nSkipped (blank or unclear rows): $skipped';
  @override
  String finImportDone(int added, int duplicates) => 'Added: $added. Already in the database: $duplicates.';
  @override
  String get finTransfers => 'Earlier transfers';
  @override
  String get finTransferNew => 'Move money';
  @override
  String get finTransferEdit => 'Transfer';
  @override
  String get finTransfer => 'Transfer';
  @override
  String get finAccountBalance => 'Account balance';
  @override
  String get finStartBalance => 'Starting amount';
  @override
  String get finInTotal => 'Count in the total';
  @override
  String get finAdjustInStats => 'Count the change in statistics';
  @override
  String get finAccountDelete => 'Delete account';
  @override
  String get finAccountDeleteText => 'The account disappears from the list; its operations stay in the journal.';
  @override
  String get finAccountDeleteTitle => 'Delete the account?';
  @override
  String get enterAccountName => 'Enter the account name';
  @override
  String get finPickAccounts => 'Pick two different accounts';
  @override
  String get finNoTransfers => 'No transfers this month';
  @override
  String get finBalanceHint => 'Changing the amount creates an adjustment: a decrease counts as an expense, an increase as income.';
  @override
  String get finPerMonth => 'per month';
  @override
  String get finOtherCat => 'Other';
  @override
  String get finMean => 'Average';
  @override
  String get finMedian => 'Median';
  @override
  String get finNormalLimits => 'Typical range';
  @override
  String get finVerdictHigh => 'This is better than usual.';
  @override
  String get finVerdictLow => 'This is worse than usual.';
  @override
  String get finVerdictNormal => 'About the same as usual.';
  @override
  String get finVerdictMoreExp => 'This is more than usual.';
  @override
  String get finVerdictLessExp => 'This is less than usual.';
  @override
  String get finTypicalHelp =>
      'This is the range where your monthly result usually falls, based on the last 12 months (average ±2σ). Going outside it means an unusually good or bad month.';
  @override
  String get finBackToResult => 'Back';
  @override
  String get finTrendYear => 'Trend for the year';
  @override
  String get finPickRangeEnd => 'Tap a second day to set the end of the period';
  @override
  String finOpsCountLine(int n) => 'Operations: $n';
  @override
  String finDayHeader(int day, int month) => '${const [
        '', 'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
        'September', 'October', 'November', 'December'
      ][month]} $day';
  @override
  String finAdjustGroup(int count) => 'Account adjustments ($count)';
  @override
  String get finAdjustNotInStats => 'Not in statistics';
  @override
  String get finAdjustInStatsNote => 'Counted in statistics';
  @override
  String get finOutOfLimits => 'Outside the normal range';
  @override
  String get finMonthDot => 'Month';
  @override
  String get finTapTwoPoints => 'Tap two points to compare months.';
  @override
  String get finAllInRange => 'All months are within the normal range.';
  @override
  String get finCategoryByYear => 'year to date';
  @override
  String get finTransfersBetween => 'Transfers between accounts';
  @override
  String get finTransfersNote => 'Not counted as expense or income, so money is not counted twice.';
  @override
  String get finNewOperation => 'New operation';
  @override
  String get finNoOperations => 'No operations';
  @override
  String get finAllAccounts => 'All accounts';
  @override
  String get finAllCategories => 'All categories';
  @override
  String finFilterClear(String name) => 'Clear filter: $name';
  @override
  String get finExportTitle => 'Export to Excel';
  @override
  String get finExportAll => 'All operations';
  @override
  String get finExportSummarySheet => 'Totals';
  @override
  String get finExportWithSummary => 'Totals-by-category sheet';
  @override
  String get finExportWithComment => '«Comment» column';
  @override
  String get finExportWithAccount => '«Account» column';
  @override
  String finEntryWrittenOff(String v) => 'charged to account: $v';
  @override
  String get finExportAction => 'Save and share';
  @override
  String get finExportNothing => 'No operations to export for this period';
  @override
  String get finColKind => 'Type';
  @override
  String get finColDescription => 'Description';
  @override
  String get finColTotal => 'Total';
  @override
  String get finCustomTitle => 'Custom period';
  @override
  String get finShow => 'Show';
  @override
  String finExportRows(int n, String period) => 'Rows: $n · $period';
  @override
  String get receiptOnPhoneOnly =>
      'Text recognition works on the phone. Fill in the table by hand here.';
  @override
  String get receiptNoRows =>
      'Could not recognize the items. Take a straighter photo in good light, or fill in the table by hand.';
  @override
  String receiptRows(int n) => _n(n, 'row', 'rows');
  @override
  String receiptOk(String rows) =>
      'Receipt recognized · $rows · the total matches the receipt ✓';
  @override
  String receiptMismatch(String rows, String declared, String table) =>
      'Receipt recognized · $rows. The receipt total is $declared, the table has $table - check the rows.';
  @override
  String receiptAdjust(String rows, String items, String receipt, String diff) =>
      'Total doesn\'t match · $rows for $items, receipt says $receipt. The receipt total is used; the difference $diff is added as an «Adjustment» row.';
  @override
  String receiptTotalOnly(String total) =>
      'The items could not be read · total doesn\'t match. The receipt total ($total) is used as an «Adjustment» row: add the items or retake the photo.';
  @override
  String get receiptAdjustName => 'Adjustment';
  @override
  String get receiptMarkupOpen => 'Check receipt';
  @override
  String receiptMarkupFailed(String why) => 'Markup failed ($why): only the text was read.';
  @override
  String receiptRecoverSkipped(String why) => 'Some re-reading steps were skipped ($why); markup rules still ran.';
  @override
  String get receiptMarkupTitle => 'Receipt markup';
  @override
  String get receiptMarkupNoImage => 'The receipt image was not kept: only the items are shown.';
  @override
  String receiptMarkupClass(String cls) => const {
        'NAME': 'name',
        'ITEM': 'item sum',
        'PRICE': 'unit price',
        'QTY': 'quantity',
        'TOTAL': 'total',
        'DISC': 'discount',
        'VAT': 'VAT',
      }[cls] ??
      cls;
  @override
  String receiptMarkupSum(String rows, String total) => 'Items: $rows · receipt: $total';
  @override
  String receiptCheck(String rows) =>
      'Receipt recognized · $rows. Check the table: recognition can make mistakes.';
  @override
  String get receiptFailed => 'Could not recognize the receipt. Fill in the table by hand.';
  @override
  String get tapPlusToAdd => 'Tap “+” to add.';
  @override
  String get lessonHelp => 'Show me how it works';
  @override
  String get learnOffer => "Not sure where to start? I'll show you in a few minutes.";
  @override
  String get learnOfferShow => 'Show me';
  @override
  String get receiptFailedSum => 'Could not read the receipt. Enter the amount by hand.';
  @override
  String get finChooseCategory =>
      'Choose a category from the list or create a new one ("+ New").';
  @override
  String finBadRows(int n) =>
      '${n == 1 ? 'One row is' : '$n rows are'} missing a name, a quantity (more than 0; whole for "pcs") or a price. Fix them or delete the row.';
  @override
  String get notRecorded => 'Not recorded';
  @override
  String get finNegative => 'The amount cannot be negative. Enter a positive number.';
  @override
  String get finEnterSum => 'Enter an amount or fill in the table.';
  @override
  String get finSumMismatch => 'The total does not match';
  @override
  String finSumMismatchText(String table, String receipt) =>
      'The table has $table, and the receipt $receipt. Most likely a row was recognized incorrectly. Record anyway?';
  @override
  String get recordAction => 'Record';
  @override
  String get check => 'Check';
  @override
  String recordedToStock(bool expense, int n) =>
      'Recorded · ${expense ? 'to stock' : 'from stock'}: $n';
  @override
  String get recorded => 'Recorded';
  @override
  String recordFailed(String details) => 'Could not record: $details';
  @override
  String finFixedByHand(String table) => 'corrected by hand · table $table';
  @override
  String finDiscount(String v) => ' · discount −$v';
  @override
  String get sum => 'Amount';
  @override
  String get fromTable => '↺ from the table';
  @override
  String get newCategoryShort => '+ New';
  @override
  String get receiptReading => 'Recognizing the receipt…';
  @override
  String get receiptPhoto => 'Photograph a receipt';
  @override
  String get finChooseAccount => 'Choose account';
  @override
  String get finTransferNeedTwo => 'A transfer needs two accounts. Add another one in "Accounts".';
  @override
  String get transferFromShort => 'From account';
  @override
  String get transferToShort => 'To account';
  @override
  String get transferFromAccount => 'Transfer from account';
  @override
  String get transferToAccount => 'Transfer to account';
  @override
  String get aiAssistant => 'AI assistant';
  @override
  String get assistantBubbleSetting => 'Show the AI assistant bubble';
  @override
  String get assistantBubbleHint => 'Drag the bubble anywhere. When off, open the assistant from the "AI assistant" menu item';
  @override
  String get finCurrencyChangeTitle => 'Change the account currency?';
  @override
  String get finCurrencyChangeBtn => 'Convert';
  @override
  String get finCurrencyNoRate => 'No exchange rate for this currency. Try again when you are online';
  @override
  String finCurrencyChangeText(String before, String after, String rate) =>
      'The balance, operations and transfers will be converted at the NBU rate ($rate): $before → $after';
  @override
  String get notifOff => 'Off';
  @override
  String get finBalanceDetails => 'Balance details';
  @override
  String get finBalanceAll => 'Summary (all accounts)';
  @override
  String get finBalanceIncluded => 'Included in the total';
  @override
  String get finBalanceExcluded => 'Not included in the total';
  @override
  String get swapAccounts => 'Swap accounts';
  @override
  String get notifTitle => 'Notifications';
  @override
  String get notifSummary => 'Round reminders: time and days';
  @override
  String get notifEnabled => 'Round notifications';
  @override
  String get notifWhen => 'When to remind';
  @override
  String get notifRound => 'Round reminder';
  @override
  String get notifRoundHint => 'in the morning, when a hive is due';
  @override
  String get notifRepeatName => 'Second reminder';
  @override
  String get notifRepeatHint => 'if the round is not marked yet';
  @override
  String get notifDays => 'On which days';
  @override
  String get notifDaily => 'Every day';
  @override
  String get notifCustom => 'Custom';
  @override
  String get notifHintDaily => 'Reminders come every day when some hives are due.';
  @override
  String get notifHint52 => '5 days of reminders, 2 quiet. Tap a day to start from it.';
  @override
  String get notifHint22 => '2 days of reminders, 2 quiet. Tap a day to start from it.';
  @override
  String get notifHintCustom => 'Tap the days you want reminders. Tap again to remove.';
  @override
  String get notifDaysChosen => 'Days chosen:';
  @override
  String get notifSave => 'Save';
  @override
  String get notifOffNote => 'Notifications are off.';
  @override
  String get notifEndedTitle => 'Your schedule has ended';
  @override
  String get notifEndedText => 'Fill it in again so reminders do not stop.';
  @override
  String get moreCategories => 'More';
  @override
  String get searchHint => 'Search';
  @override
  String get chooseAccount => 'Account';
  @override
  String get reshoot => 'Retake';
  @override
  String get toStock => 'To stock';
  @override
  String get fromStock => 'From stock';
  @override
  String get goods => 'Item';
  @override
  String get qtyShort => 'Qty';
  @override
  String get price => 'Price';
  @override
  String inStockAmount(String amount) => 'in stock · $amount';
  @override
  String willWriteOff(String amount) => 'will write off $amount';
  @override
  String moreThanStock(String amount) => 'more than in stock · adjustment +$amount';
  @override
  String get newGoods => 'new item';
  @override
  String get notInStock => 'not in stock';
  @override
  String checkPrice(String v) => 'check the price · usually $v ₴';
  @override
  String sumOf(String v) => 'total $v';
  @override
  String get putToStock => 'Put in stock';
  @override
  String get writeOffFromStock => 'Write off from stock';
  @override
  String get deleteRow => 'Delete row';
  @override
  String get addRow => '+ Row';
  @override
  String tableOf(String v) => 'table $v';
  @override
  String get leaveUnsavedTitle => 'Leave without saving?';
  @override
  String get leaveUnsavedText => 'The data you entered will not be recorded.';
  @override
  String get leave => 'Leave';
  @override
  String get stay => 'Stay';
  @override
  String get newExpense => 'New expense';
  @override
  String get newIncome => 'New income';
  @override
  String get add => 'Add';
  @override
  String get unitShort => 'Unit';
  @override
  String get enterCategoryName => 'Enter the category name.';
  @override
  String saveFailed(String details) => 'Could not save: $details';
  @override
  String get error => 'Error';
  @override
  String get categoryDeleteTitle => 'Delete the category?';
  @override
  String get categoryDeleteText =>
      'Old operations keep their category, but no new ones can be created in it.';
  @override
  String get finCatOften => 'Often';
  @override
  String get categoryNew => 'New category';
  @override
  String get catGoesToStock => 'Items go to stock';
  @override
  String get catFromStock => 'Items are written off from stock';
  @override
  String get catGoesToStockHint => 'The expense table rows become an arrival';
  @override
  String get catFromStockHint => 'The income table rows write off the balance (a sale)';
  @override
  String get icon => 'Icon';
  @override
  @override
  String get finHideAmounts => 'Hide or show amounts';
  @override
  String finColorName(String key) => const {'coral': 'Coral', 'sand': 'Sand', 'mint': 'Mint', 'cyan': 'Cyan', 'lavender': 'Lavender', 'blush': 'Blush', 'orange': 'Orange', 'light': 'Light yellow', 'green': 'Green', 'sky': 'Sky', 'indigo': 'Indigo', 'pink': 'Pink', 'terra': 'Terracotta', 'lime': 'Lime', 'aqua': 'Aqua', 'teal': 'Teal', 'violet': 'Violet', 'rose': 'Rose', 'crimson': 'Crimson', 'amber': 'Amber', 'olive': 'Olive', 'blue': 'Blue', 'purple': 'Purple', 'magenta': 'Magenta', 'brown': 'Brown', 'honey': 'Honey', 'moss': 'Moss', 'navy': 'Navy', 'plum': 'Plum', 'wine': 'Wine', 'cloud': 'Cloud', 'stone': 'Stone', 'nut': 'Nut', 'slate': 'Slate', 'graphite': 'Graphite', 'ink': 'Ink'}[key] ?? key;
  @override
  String finIconName(String key) => const {'cart': 'Shopping', 'food': 'Food', 'home': 'Home', 'car': 'Car', 'health': 'Health', 'hive': 'Hive', 'honey': 'Honey', 'sugar': 'Sugar', 'gift': 'Gift', 'school': 'Education', 'phone': 'Phone', 'other': 'Other', 'wallet': 'Wallet', 'card': 'Card', 'bank': 'Bank', 'savings': 'Savings', 'safe': 'Safe', 'coins': 'Coins', 'dollar': 'Dollar', 'euro': 'Euro', 'invest': 'Investments', 'briefcase': 'Briefcase', 'phone_pay': 'Phone payment'}[key] ?? 'Icon';
  @override
  String finAllIcons(int n) => 'All icons ($n) · search';
  @override
  List<String> get finIconGroups => const ['Money & banks', 'Apiary', 'Farm', 'Transport', 'Home & utilities', 'Shopping & food', 'Beauty & health', 'Family & pets', 'Leisure & education', 'Other'];
  @override
  String get categoryDelete => 'Delete category';
  @override
  String get create => 'Create';
  @override
  String finNotInStock(String name) =>
      '"$name" is not in stock - first add an arrival (for example, honey extracted) or untick "from stock".';
  @override
  String finUnitMismatch(String name, String stockUnit, String unit, String density) =>
      '"$name" is kept in stock in "$stockUnit", but sold in "$unit". You can only sell in the same units (kg and l are converted: 1 l = $density kg).';
  @override
  String get finRecordNotFound => 'Record not found';
  @override
  String get finCancelledNotEdited => 'A cancelled record cannot be edited';
  @override
  String get finSumLocked =>
      'The amount cannot be changed: it is made up of the table rows. Cancel the record and enter a new one.';
  @override
  String get finAlreadyCancelled => 'This record is already cancelled';

  // ---- Параметри ----
  @override
  String records(int n) => _n(n, 'record', 'records');
  @override
  String get paramEdit => 'Edit reading';
  @override
  String get paramNew => 'New reading';
  @override
  String get paramBaseNameLocked => 'The name of this reading cannot be changed';
  @override
  String get dataType => 'Data type';
  @override
  String get listOptions => 'List options';
  @override
  String get paramBaseTypeLocked => 'The type of this reading cannot be changed';
  @override
  String get paramTypeLocked =>
      'There are records already, so the data type cannot be changed. To change the type, create a new reading and move the history into it.';
  @override
  String get paramTypeFree => 'The data type can be changed while there are no records.';
  @override
  String get paramMoveHistoryDots => 'Move history…';
  @override
  String get paramDelete => 'Delete reading';
  @override
  String get paramNeedName => 'That will not work - enter the name';
  @override
  String get paramNeedType => 'Choose the data type';
  @override
  String get paramNeedTwoOptions => 'That will not work - add at least two options';
  @override
  String get paramMoveWhere => 'Where to move the history?';
  @override
  String paramFrom(String name, String type) => 'From "$name" ($type)';
  @override
  String get paramNewDots => '+ Reading';
  @override
  String paramMoveText(String from, String to, String type, String records) =>
      '$records of history will be moved from "$from" to "$to" ($type) with the same dates and objects.';
  @override
  String paramMoveSkipped(String records, String type, String from) =>
      '\n\n$records do not fit the type "$type" - they stay in "$from".';
  @override
  String paramMoveReplace(String from, String to) =>
      '\n\nWherever "$from" was, "$to" will appear.';
  @override
  String get paramMoveHistory => 'Move history';
  @override
  String paramMoveAndDelete(String name) => 'Move and delete "$name"';
  @override
  String paramMoved(int moved, int skipped) =>
      'Records moved: $moved.${skipped > 0 ? '\nDid not fit the type and stayed: $skipped.' : ''}';
  @override
  String paramBaseNoDelete(String name) => 'The app needs "$name" - it cannot be deleted.';
  @override
  String get cannotDelete => 'Cannot delete';
  @override
  String paramDeleted(String name) => '"$name" deleted';
  @override
  String get paramTableOther => 'What to record';
  @override
  String get paramAlwaysSuffix => ' · always on';
  @override
  String get paramActHistory => 'Record history';
  @override
  String get paramActRename => 'Rename';
  @override
  String paramShowInCard(String name) => '$name: show on the card';
  @override
  String get paramTable => 'What to record';
  @override
  String get paramCreate => 'Add your own reading';
  @override
  String get paramNoneYet => 'No readings yet.\nAdd the first one with the yellow "+".';
  @override
  String get editAction => 'Edit';
  @override
  String get scopeHive => 'This hive';
  @override
  String get scopeSame => 'The same ones';
  @override
  String scopeKind(String kind) => 'All "$kind"';
  @override
  String get scopeApiary => 'Whole apiary';
  @override
  String get applyTo => 'For:';

  // ---- Огляд вулика ----
  @override
  String get fillParams => 'Inspection';
  @override
  String get feedNeedQty => 'Feeding: enter the quantity';
  @override
  String feedOnlyInStock(String amount) => 'Feeding: only $amount in stock';
  @override
  String fillWholeFrom0(String name) => '"$name": enter a whole number from 0';
  @override
  String fillNumber(String name) => '"$name": enter a number';
  @override
  String get feedFromStock => 'Feeding from stock';
  @override
  String get dontWriteOff => 'Do not write off';
  @override
  String stockItemHas(String name, String amount) => '$name (have $amount)';
  @override
  String howMuch(String unit) => 'How much, $unit';
  @override
  String get choose => 'Choose';

  // ---- Конструктор шаблону ----
  @override
  String get templateNew => 'New template';
  @override
  String get drawType => 'Type to draw';
  @override
  String get templateAddCell => 'Add at least one cell';
  @override
  String get templateName => 'Template name';
  @override
  String get templateApplyTitle => 'Apply to the hives?';
  @override
  String templateApplyText(String name, int n) =>
      'Hives already placed from the template "$name": $n. Apply the new set of readings to them? The value history is kept.';
  @override
  String get apply => 'Apply';
  @override
  String get dontChange => 'Do not change';
  @override
  String get templateLeaveText => 'Changes to the template will be lost.';
  @override
  String templateAdding(String what) => 'Adding: $what   ·   tap a cell to remove it';
  @override
  String get templateDragHint => 'Drag to move · above it - rotate and delete';
  @override
  String get templateMoveHint =>
      'Moving: take an item with your finger and drag (the arrows are only a hint)';
  @override
  String get templateInfoRight => 'Item information';
  @override
  String get templateTapItem => 'Tap an item to see its information';
  @override
  String get finishMoving => 'Finish moving';
  @override
  String get moving => 'Moving';

  // ---- Чек на склад ----
  @override
  String get receiptNoRowsAdd =>
      'Could not recognize the items. Try a straighter photo in good light, or add rows by hand.';
  @override
  String get receiptCheckTable => 'Check the table: recognition can make mistakes.';
  @override
  String get receiptBlurry => 'The photo is blurry: retake the receipt closer, in even light.';
  @override
  String get receiptShareTitle => "Help improve recognition?";
  @override
  String get receiptShareText => "Send receipt photos to the developer so recognition can be trained on real receipts? A receipt may show part of a card number. The photo is not linked to your name or email. You can turn it off in Settings.";
  @override
  String get receiptShareYes => "Yes, send";
  @override
  String get receiptShareNo => "No";
  @override
  String get receiptShareSection => "Receipts";
  @override
  String get receiptShareSetting => "Send receipt photos to the developer";
  @override
  String get receiptShareHint => "To improve recognition. A receipt may show part of a card number; the photo is not linked to your name or email. Turn off to stop sending new photos.";
  @override
  String get receiptFailedAdd => 'Could not recognize the receipt. Add rows by hand.';
  @override
  String get listCopied => 'List copied';
  @override
  String get receiptNothingChecked => 'Nothing to record: tick at least one item.';
  @override
  String receiptBadRows(int n) =>
      '${n == 1 ? 'One row is' : '$n rows are'} missing a name, a quantity (more than 0) or a price. Fix them or untick them.';
  @override
  String receiptAdded(int n, int created, int topped) =>
      'Added to stock: $n (new - $created, topped up - $topped)';
  @override
  String get receiptTitle => 'Receipt';
  @override
  String get addRowButton => '+ Row';
  @override
  String get totalColon => 'Total: ';
  @override
  String get copyList => 'Copy list';
  @override
  String get addToStock => 'Add to stock';

  // ---- Відгук ----
  @override
  String get feedbackIntro =>
      'Want to share something valuable, suggest an idea or report a problem with the app? Write to us, it means a lot.';
  @override
  String get feedbackTooShort => 'Write at least a few words';
  @override
  String get feedbackThanks => 'Thank you! Your message has been sent.';
  @override
  String get feedbackNotConfigured =>
      'Sending feedback is not set up in this version of the app yet.';
  @override
  String get feedbackSendFailed => 'Could not send. Check the internet and try again.';
  @override
  String get notSent => 'Not sent';
  @override
  String feedbackCopyHint(String reason, bool notConfigured, String email) =>
      '$reason\n\n${notConfigured ? 'Copy' : 'Or copy'} the text and send it to $email';
  @override
  String get copyAction => 'Copy';
  @override
  String feedbackTo(String email, String text) => 'To: $email\n\n$text';
  @override
  String get feedbackCopied => 'Text and address copied';
  @override
  String get yourMessage => 'Your message…';
  @override
  String get sending => 'Sending…';
  @override
  String get send => 'Send';
  @override
  String get feedbackChatHint => 'The developer replies here. When an answer comes, a red dot appears on the menu.';
  @override
  String get developer => 'Developer';
  @override
  String get waitingInternet => 'waiting for internet';

  // ---- Навчання (екран) ----
  @override
  String get lessonResumeAsk =>
      'You have already started this lesson. Continue where you stopped, or start over?';
  @override
  String get fromStart => 'Start over';
  @override
  String get lessonSoon => 'This lesson is still being prepared - it will appear soon.';
  @override
  String get lessonBasics => 'First hive';

  // ---- Захист входу (налаштування) ----
  @override
  String get secTitle => 'Sign-in protection';
  @override
  String secTelegramLinked(String phone) => 'Telegram linked: $phone';
  @override
  String get secTelegramNone => 'Telegram is not linked. With it you can sign in without Google.';
  @override
  String get secLinkTelegram => 'Link Telegram';
  @override
  String get secLinkedOk => 'Telegram linked';
  @override
  String get secPinOn => 'PIN is on';
  @override
  String get secPinOff => 'PIN is off. A PIN protects the account even if someone gets into your Telegram.';
  @override
  String get secPinEnable => 'Turn on PIN';
  @override
  String get secPinChange => 'Change PIN';
  @override
  String get secPinDisable => 'Turn off PIN';
  @override
  String get secPinCurrent => 'Current PIN';
  @override
  String get secPinDisableWarn => 'Without a PIN sign-in protection is weaker. Confirm with the current PIN.';
  @override
  String secPinScheduled(String when) => 'The PIN will be turned off $when. If it was not you, tap “Not me” in the bot message.';
  @override
  String get secPinDisabledNow => 'PIN turned off';
  @override
  String get secPinChanged => 'PIN changed';
  @override
  String get secPinEnabled => 'PIN turned on';
  @override
  String get secPinLocked => 'Too many failed attempts. Try later.';
  @override
  String get secSignOutAll => 'Sign out everywhere';
  @override
  String get secSignOutAllText => 'All devices you are signed in on will be signed out. Data stays on the devices and on the server.';
  @override
  String get secLoadFailed => 'Could not get the protection status. Check the internet.';
  @override
  String get secSave => 'Save';

  // ---- Вхід через Telegram і PIN ----
  @override
  String get signInTelegram => 'Sign in with Telegram';
  @override
  String get tgTitle => 'Telegram sign-in';
  @override
  String get tgStarting => 'Getting ready…';
  @override
  String get tgNumberLabel => 'Number for the bot';
  @override
  String get tgStep1 => 'Tap “Open Telegram” and start the bot.';
  @override
  String get tgStep2 => 'In the bot, pick the number shown above.';
  @override
  String get tgStep3 => 'Tap “Share number”: Telegram confirms the number is yours.';
  @override
  String get tgOpenTelegram => 'Open Telegram';
  @override
  String get tgWaiting => 'Waiting for confirmation in Telegram…';
  @override
  String tgExpiresIn(String t) => 'Valid for $t more';
  @override
  String get tgOpenFailed => 'Could not open Telegram. Install it and try again.';
  @override
  String get tgExpired => 'Time is up. Start again.';
  @override
  String get tgCancelled => 'Sign-in was cancelled in Telegram. Start again.';
  @override
  String get tgTryAgain => 'Try again';
  @override
  String get tgOffline => 'Cannot reach the server. Check the internet.';
  @override
  String get tgFailed => 'Could not sign in. Try again.';
  @override
  String get tgTooMany => 'Too many attempts. Wait a few minutes.';
  @override
  String get tgNotConfigured => 'Telegram sign-in is not set up in this build.';
  @override
  String get pinSetupTitle => 'Choose a PIN';
  @override
  String get pinSetupText => 'The PIN protects your account if someone gets into your Telegram. At least 6 characters, digits or letters.';
  @override
  String get pinField => 'PIN';
  @override
  String get pinRepeat => 'Repeat the PIN';
  @override
  String get pinMismatch => 'The PINs do not match';
  @override
  String get pinSave => 'Save PIN';
  @override
  String get pinEnterTitle => 'Enter your PIN';
  @override
  String get pinEnterText => 'This account is protected by a PIN.';
  @override
  String get pinWrong => 'Wrong PIN';
  @override
  String pinLocked(String t) => 'Too many attempts. Try again in $t.';
  @override
  String get pinForgot => 'Forgot your PIN?';
  @override
  String get pinRecoveryTitle => 'Recover access';
  @override
  String get pinRecoveryText => 'We will send a code to your Telegram. Tap the button under the message and the app continues on its own. Or enter the code and choose a new PIN.';
  @override
  String get pinRecoveryField => 'Recovery code';
  @override
  String get recoverySendCode => 'Send the code to Telegram';
  @override
  String get recoverySent => 'The code was sent to Telegram and is valid for 2 minutes. Tap the button in the message or enter the code.';
  @override
  String get recoveryConfirmed => 'Confirmed in Telegram. Choose a new PIN.';
  @override
  String get recoveryTooSoon => 'A code was just sent. Wait half a minute.';
  @override
  String get recoveryNeedCode => 'Tap the button in Telegram or enter the code.';
  @override
  String get recoverySendAgain => 'Send the code again';
  @override
  String get recoveryScheduledTitle => 'New PIN saved';
  @override
  String recoveryScheduled(String when) =>
      'Your account is open on another device, so the new PIN takes effect $when. Then all devices sign out and you sign in with the new PIN. If this was not you, tap "Not me" in Telegram.';
  @override
  String recoveryWhen(String time, {required bool tomorrow, required String date}) =>
      tomorrow ? 'tomorrow at $time' : 'on $date at $time';
  @override
  String get pinNewField => 'New PIN';
  @override
  String get pinContinue => 'Continue';

  // ---- Вхід ----
  @override
  String get signingIn => 'Signing in…';
  @override
  String get signInGoogle => 'Sign in with Google';
  @override
  String get continueNoSignIn => 'Continue without signing in';
  @override
  String get noSignInHint => 'Without signing in, records stay only on this phone. You can sign in any time: "Sign in" at the bottom of the menu.';

  // ---- Що нового ----
  @override
  String whatsNewVersion(String v) => 'What\'s new · $v';
  @override
  String whatsNewMore(int changes, int fixes) {
    final c = '$changes ${changes == 1 ? 'change' : 'changes'}';
    final f = '$fixes ${fixes == 1 ? 'fix' : 'fixes'}';
    return 'Also: ${[if (changes > 0) c, if (fixes > 0) f].join(' and ')}';
  }
  @override
  String get fixed => 'Fixed';
  @override
  String get toWork => 'Get to work';

  // ---- Нова пасіка ----
  @override
  String get apiaryName => 'Apiary name';

  // ---- Уроки ----
  @override
  String get lessonExtraParam => 'Open brood';
  @override
  String get lessonExtraUnit => 'frames';
  @override
  String get lessonStockItem => 'Hive body 300';
  @override
  String get lessonFinAccount => 'Card';
  @override
  String get lessonFinCategory => 'Foundation';
  @override
  String get lessonFinIncome => 'Honey sales';
  @override
  String get lessonFramesParam => 'Honey frames';
  @override
  String get lpEnter => 'Enter ';
  @override
  String get lpIntoName => ' in the “Name” field.';
  @override
  String get lpIntoUnit => ' in the “Unit” field.';
  @override
  String get lessonTypeHere => 'Type here';
  @override
  String get lpPickShort => 'Choose ';
  @override
  String lessonEnterIt(String what) => 'Enter "$what"';
  @override
  String lessonSetIt(String what) => 'Set “$what”';
  @override
  String get lp5unitB => 'pcs';
  @override
  String get lessonParamsTitle => 'What to record';

  // ---- Типи даних і дані ----
  @override
  List<String> get dataTypeLabels =>
      const ['Text', 'Whole number', 'Decimal number', 'Date', 'Yes / No', 'List', 'Color'];
  @override
  String get qrThisCode => 'this code';
  @override
  String qrNumberShort(String n) => 'No. $n';
  @override
  String qrWasUnlinked(String label) =>
      '$label was linked before, but has been removed (the label was reissued or the link cancelled).';
  @override
  String qrHiveDeleted(String label) => '$label is linked to a hive that has been deleted.';
  @override
  String qrHiveArchived(String label) => '$label is linked to an archived hive.';
  @override
  String qrNoApiary(String label) => '$label is linked to an object without an apiary.';
  @override
  String qrApiaryDeleted(String label) => '$label is linked to a hive of a deleted apiary.';
  @override
  String qrCannotOpen(String label) => '$label is linked, but the hive could not be opened.';
  @override
  String get deletedGroup => 'Deleted group';
  @override
  String get deletedObject => 'Deleted object';
  @override
  String hiveN(int n) => 'Hive $n';
  @override
  String get stockItemNotFound => 'Item not found';
  @override
  String get cancelCannotBeCancelled => 'A cancellation cannot be cancelled';
  @override
  String get overwrittenCannotBeCancelled => 'An old "overwritten" record cannot be cancelled';
  @override
  String cannotCancelPartlyWrittenOff(String left) =>
      'Cannot cancel: part has already been written off (balance: $left)';
  @override
  String cannotWriteOffMore(String left) =>
      'You cannot write off more than there is in stock (balance: $left)';

  // ---- Звіт, налаштування пасіки, календар, уроки ----
  @override
  String apiaryReportOf(String name) => 'Apiary report "$name"';
  @override
  String get apiaryReportHint =>
      'Excel: the latest values of all hives and the whole record history';
  @override
  String get apiaryReportEmpty => 'There are no hives in this apiary yet - the report is empty.';
  @override
  String get roundEveryLabel => 'Do a round every, days';
  @override
  String get roundEveryNote =>
      'Applies to all hives in the apiary. A hive can have its own in the "Inspect" form.';
  @override
  List<String> get weekdaysShort => const ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];
  @override
  String get pickDate => 'Pick a date';
  @override
  String get chooseTimeTitle => 'Choose a time';
  @override
  String get finishTutorialLower => 'finish the tutorial';
  @override
  String get finish => 'Finish';
  @override
  String get textTypeIcon => 'Aa';
  @override
  String get optionAddHint => 'Add an option (for example, "Strong")';
  @override
  String get optionAdd => 'Add option';

  // ---- Сповіщення ----
  @override
  String get remindersChannel => 'Round reminders';
  @override
  String get remindersChannelText =>
      'Reminds you to inspect hives at the set interval: in the morning and, if the round is not done, at 14:00';
  @override
  String get feedbackChannel => 'Developer replies';
  @override
  String get feedbackChannelText => 'A reply to your feedback in the app';
  @override
  String get reminder => 'Reminder';
  @override
  String hiveListMore(String names, int n) => '$names and $n more';
  @override
  String roundInspect(int n, String list) => 'Inspect ${_n(n, 'hive', 'hives')}: $list';
  @override
  String roundLeft(int n, String list) => '${_n(n, 'hive', 'hives')} left to inspect: $list';

  // ---- Склад: назви операцій ----
  @override
  String get moveOut => 'Written off';
  @override
  String moveOutReason(String reason) => 'Written off: $reason';
  @override
  String get moveInvShort => 'Stocktaking: shortage';
  @override
  String get moveInvOver => 'Stocktaking: surplus';
  @override
  String get moveInvSame => 'Stocktaking: no differences';
  @override
  String get moveCancel => 'Record cancellation';
  @override
  String get moveSet => 'Overwritten (old record)';

  // ---- Файли й Excel ----
  @override
  String fileBuildFailed(String details) => 'Could not build the file:\n$details';
  @override
  String get saveHistory => 'Save history';
  @override
  String get saveCancelled => 'Saving cancelled.';
  @override
  String savedAt(String path) => 'Saved:\n$path';
  @override
  String get saved => 'Saved.';
  @override
  String savedFallback(String path) =>
      'Could not open the save dialog - the file was saved here:\n$path';
  @override
  String fileSaveFailed(String details) => 'Could not save the file:\n$details';
  @override
  String get saveReport => 'Save report';
  @override
  String shareFailed(String details) => 'Could not share the file:\n$details';
  @override
  String get sheetLatest => 'Latest values';
  @override
  String get dateTime => 'Date and time';
  @override
  String get parameter => 'Reading';
  @override
  String get value => 'Value';
  @override
  String get objectOrGroup => 'Object / group';
  @override
  String get saveLabels => 'Save labels';
  @override
  String get hiveQrCodes => 'Hive QR codes';

  // ---- Помилки зв'язку й копій ----
  @override
  String get errNoServer => 'no connection to the server';
  @override
  String errNoServerDetails(String d) => 'no connection to the server ($d)';
  @override
  String get errServerNoAnswer => 'the server is not responding';
  @override
  String get errTls => 'could not establish a secure connection';
  @override
  String errServerBusy(int s) => 'the server is temporarily unavailable ($s)';
  @override
  String errServerRejected(int s, String m) => 'the server rejected it ($s): $m';
  @override
  String get errSignInAgain => 'you need to sign in again';
  @override
  String get errOtherAccount => 'the phone has data from another Google account';
  @override
  String get errNeedsChoice =>
      'waiting for your choice: what to do with the phone and server data';
  @override
  String get errNoServerLater => 'no connection to the server - try later';
  @override
  String get errSyncRunning => 'sync is in progress - try again in a minute';
  @override
  String errBackupTooBig(int mb) => 'the copy is too big for the server ($mb MB)';
  @override
  String get errBackupArrivedBroken => 'the copy arrived damaged - try again';
  @override
  String get errBackupBrokenNotSaved => 'the copy is damaged - not saved';
  @override
  String get errSnapshotBroken => 'the database snapshot is damaged';
  @override
  String get errInMemory => 'the database is in memory - nothing to copy';
  @override
  String get errBackupBroken => 'the copy is damaged';
  @override
  String get errBackupGone => 'the copy no longer exists';
  @override
  String get errLoginServerOdd => 'the sign-in server returned an unexpected response';
  @override
  String get errGoogleNotConfigured => 'Google sign-in is not set up in this build';
  @override
  String get errServerNotConfigured => 'The server is not set up in this build';

  // ---- Помічник: підказки, картки ----
  @override
  String get assistantReplyLanguageHint => '\n[Interface language: English - reply in English]';
  @override
  String get assistantWhatCanYouDo => 'What can you do?';
  @override
  String get sugSpentMonth => 'How much did I spend this month?';
  @override
  String get sugAddExpense => 'Add an expense';
  @override
  String get sugLowStock => 'What is running low in stock?';
  @override
  String get sugAddSugar => 'Add a sugar arrival';
  @override
  String get sugDueHives => 'Which hives need inspecting?';
  @override
  String get sugHowManyHives => 'How many hives do I have?';
  @override
  String get sugLastRecord => 'What did I record last?';
  @override
  String get sugOpenStock => 'Open stock';
  @override
  String get assistantDemoReply => 'Demo mode for now: the assistant server is not connected.';
  @override
  String get assistantLimitText =>
      'Could not answer in a few steps. Please ask in a simpler way.';
  @override
  Map<String, String> get screenLabels =>
      const {'finance': 'Finances', 'finance_add': 'New record', 'stock': 'Stock', 'apiaries': 'My apiaries', 'history': 'History', 'parameters': 'What to record', 'templates': 'Templates', 'settings': 'Settings', 'helpers': 'Helpers', 'backups': 'Backups', 'receipt': 'Receipt', 'lessons': 'Tutorial', 'lesson': 'Tutorial', 'feedback': 'Feedback'};
  @override
  String mapOf(String name) => 'Map: $name';
  @override
  String cardInspection(String hive, String apiary) => 'Inspection: $hive ($apiary)';
  @override
  String cardInspectionUndo(String hive) => 'Inspection: $hive';
  @override
  String get visitDate => 'Inspection date';
  @override
  String cardStockMove(bool receive, String name) =>
      '${receive ? 'Arrival' : 'Write-off'}: $name';
  @override
  String quantityIn(String unit) => 'Quantity ($unit)';
  @override
  String get sumUah => 'Amount, UAH';
  @override
  String get comment => 'Comment';
  @override
  String cardNewStockItem(String name) => 'Arrival: $name (new stock item)';
  @override
  String cardStockIn(String name) => 'Arrival: $name';
  @override
  String get expense => 'Expense';
  @override
  String finUndo(bool income, String amount) => '${income ? 'Income' : 'Expense'} $amount UAH';
  @override
  String get text => 'Text';
  @override
  String get when => 'When';

  // Merged from main: linking labels in a row, rounds, finances
  @override
  String finCancelText(String name, String amount, String date) =>
      '"$name" $amount from $date will be marked as cancelled '
      'and won\'t count in the totals. The record stays in the history.';
  @override
  String get bindPickHint =>
      'Tap a hive to select or deselect it';
  @override
  String roundSkipped(String name) =>
      '"$name" skipped';
  @override
  String roundNoChange(String name, int done) =>
      '"$name": no changes · inspected $done';
  @override
  String roundSaved(String name, int done) =>
      '"$name" saved · inspected $done';
  @override
  String inspectionSaved(String name) =>
      'Inspection of "$name" saved';
  @override
  String inspectionSavedCount(String name, int done) =>
      'Inspection of "$name" saved. Inspected: $done';
  @override
  String get feedNotReturned =>
      'Feed not returned';
  @override
  String get inspectionUndone =>
      'Inspection undone';
  @override
  String get hiveHasQr =>
      'This hive already has a QR code';
  @override
  String get bindLabels =>
      'Link labels';
  @override
  String get bindAllLinked =>
      'All linked';
  @override
  String bindLinkedCount(int n) =>
      'Labels linked: $n';
  @override
  String bindAllDone(int n) =>
      'Labels linked: $n. All selected hives have QR codes.';
  @override
  String bindPartly(int linked, int skipped, int left) =>
      'Linked: $linked\nSkipped: $skipped\nLeft: $left\n\n'
      'Everything is saved. You can continue now or later: "Link in a row" '
      'will show only hives without a code.';
  @override
  String bindBarCount(int noCode, int chosen) =>
      'Without a code: $noCode · selected: $chosen';
  @override
  String get bindDeselect =>
      'Deselect';
  @override
  String get bindSelectAll =>
      'Select all without a code';
  @override
  String scanCount(int n) =>
      'Scan ($n)';
  @override
  String bindLinked(String name) =>
      'Linked: $name';
  @override
  String bindWithoutLabel(int n) =>
      'Without a label: $n';
  @override
  String get bindSearch =>
      'Search by name or number';
  @override
  String get bindNow =>
      'now';
  @override
  String get bindSkippedMark =>
      'skipped';
  @override
  String bindProgress(int done, int n, int linked, int skipped) =>
      '$done of $n · linked $linked · skipped $skipped';
  @override
  String bindLabelFor(String name) =>
      'Label for: $name';
  @override
  String get bindPrevHive =>
      'Previous hive';
  @override
  String get bindNextHive =>
      'Next hive';
  @override
  String get bindAimHint =>
      'Point the camera at this hive\'s label';
  @override
  String get bindList =>
      '☰ List';
  @override
  String get settingsSecModules => 'Modules';
  @override
  String get modulesCoreNote => 'Always here: the apiary map, inspections, hive records. Stock and Finances are separate parts: remove one and it leaves the switcher at the bottom.';
  @override
  String get moduleDescStock => 'Stock levels, receipts and issues, reminders to restock.';
  @override
  String get moduleDescFin => 'Expenses and income, accounts, statistics, receipt photos.';
  @override
  String get moduleDescAi => 'Records inspections and expenses for you, answers from books. Needs internet.';
  @override
  String get moduleDescQr => 'Hive stickers: point the camera and the hive opens.';
  @override
  String get modulesAddBtn => 'Add';
  @override
  String get modulesRemoveBtn => 'Remove';
  @override
  String get modulesInstalled => 'Installed';
  @override
  String get modulesVoiceName => 'Voice input';
  @override
  String get modulesVoiceDesc => 'Speak instead of typing, works offline.';
  @override
  String get modulesDownloadBtn => 'Download';
  @override
  String get modulesDownloaded => 'Downloaded';
  @override
  String get mbShort => 'MB';
  @override
  String get modulesLater => 'Later';
  @override
  String get modulesCancelBtn => 'Cancel';
  @override
  String get modulesDownloadFailed => 'Could not download. Check your internet and try again.';
  @override
  String modulesAddedTitle(String a) => 'Module “$a” added';
  @override
  String get modulesAddedText => 'Want a quick tour of how to use it? The lesson runs in a sandbox - your data won\'t change.';
  @override
  String modulesRemoveTitle(String a) => 'Remove “$a”?';
  @override
  String get modulesRemoveText => 'The section disappears from the menu and its lesson from “Lessons”. Your records stay: add it again and everything is back.';
  @override
  String modulesDownloading(String a, String b) => 'Downloading: $a of $b MB';
  @override
  String get fillLessonIntroA => 'An inspection takes 30 seconds. In «Queen», ';
  @override
  String get fillLessonIntroB => 'choose the mark colour';
  @override
  String get fillLessonIntroC => 'Use «−» and «+» to set ';
  @override
  String get fillLessonIntroD => 'how many frames have bees';
  @override
  String get fillLessonSaveA => 'Tap ';
  @override
  String get fillLessonSaveB => '. I will remind you when it is time to look again.';
  @override
  String get saveInspection => 'Save';
  @override
  String get fillDateLabel => 'Date';
  @override
  String get fillQueenMarkPrompt => 'Queen present - mark colour:';
  @override
  String get fillQueenLabel => 'Queen';
  @override
  String get queenNoMark => 'No mark';
  @override
  String get notChosen => 'Not chosen';
  @override
  String get fillOtherDate => 'Other date';
  @override
  String get basicsRoundField => 'Enter how often to do a round.';
  @override
  String get basicsRoundFieldVoice => 'Type a number, or tap the microphone and say it.';
  @override
  String get notifUnsavedTitle => 'Changes not saved';
  @override
  String get notifUnsavedText => 'Leave without saving? The changes will be lost.';
  @override
  List<String> get guideStats => const [
        'There is less money. Let us find out why! Open the menu.',
        'Pick "Statistics".',
        'The first sentence matters most: more went out than came in.',
        'And here - whether that is usual for you.',
        'One bar is one month. The last one went down.',
        'Where did the money go? Tap "Expenses".',
        'Most of it went on "Medicine". Tap it.',
        'See the jump? Tap "Medicine" again to see the purchases.',
        'Here is the reason: two big purchases!',
        'Now you know where the money goes. Look here every month!',
      ];
  @override
  String get lessonStatsCategory => 'Medicine';
  @override
  String get openLesson => 'Start';
  @override
  String get tutorialAddModule => 'Add a module';
  @override
  String assistantModuleOffer(String a) => 'There is a module “$a” for this. Want to add it? Open Settings → Modules.';

  @override
  String get menuSignIn => 'Sign in';

  @override
  String get apiaryActRound => 'Inspection interval';

  @override
  String get languageTitle => 'Language';

  @override
  List<String> get guideStockItem => const [
        'Bought something new? Tap "+".',
        'Enter "Hive body 300" in the "Name" field.',
        'Pick "pcs".',
        'Tap "Save".',
        'There it is! Now say how many you have - "Received".',
      ];

  @override
  List<String> get guideInventory => const [
        'Once a season check what you really have. Open the menu.',
        'Pick "Stocktake".',
        'Tap "Recount".',
        'There are only 6 on the shelf. Enter 6 pcs.',
        'Tap "Save".',
        'Done! The app now matches the shelf.',
      ];

  @override
  List<String> get guideAccounts => const [
        'An account is where the money is. Open the menu.',
        'Pick "Accounts".',
        'Tap "+".',
        'Enter "Card" in the "Name" field.',
        'Enter 1000 in the "Starting amount" field.',
        'Tap "Create".',
        'The account is there! Took cash from the card - "Move money".',
      ];

  @override
  List<String> get guideCategories => const [
        'A category is what the money is for. Open the menu.',
        'Pick "Categories".',
        'The main ones are there. Add your own: tap "+".',
        'Enter "Foundation" in the "Name" field.',
        'Tap "Create".',
        '"Foundation" is on the list. Now you can pick it for an expense.',
      ];

  @override
  String get lessonInspect => 'Hive inspection';

  @override
  String get lessonStock => 'Receiving and writing off';

  @override
  String get lessonStockNew => 'New item';

  @override
  String get lessonExpense => 'Record an expense';

  @override
  String get lessonQr => 'QR labels';

  @override
  String get lessonsMore => 'More lessons';

  @override
  String get lessonsNext => 'Next:';

  @override
  String get lessonsAllDone => 'You have done all the main lessons. Well done!';

  @override
  String get lessonDoneMark => 'Completed';

  @override
  String lessonMinutes(int n) => n == 1 ? '1 minute' : '$n minutes';

  @override
  String lessonTapIt(String what) => 'Tap "$what".';

  @override
  String get basicsPlaceDone => 'Your first hive is in place! Next we learn to inspect it.';

  @override
  String get basicsInspectDone => 'That is the whole round: tap a hive, write it down, save.';

  @override
  String get basicsRound => 'Inspection done! How often? Tap the square with days at the bottom right.';

  @override
  String get lp1 => 'Everyone keeps their own records. Tap the hive.';

  @override
  String lp2(String button) => 'Tap "$button".';

  @override
  String get lp3 => 'I ask about what is switched on. Add your own: tap "+".';

  @override
  String lp7(String extra) => 'Do not need "$extra"? Switch it off.';

  @override
  String get lp8 => 'Now back to the hive.';

  @override
  String get lp9 => '"Honey frames" is on the hive card now!';

  @override
  String get lt1 => 'A template puts several hives on the map at once. Open the menu.';

  @override
  String get lt2 => 'Here are your templates. A new one is the yellow "+".';

  @override
  String get lt3 => 'Let us draw some bushes. Tap "+" below.';

  @override
  String get lt4 => 'These are hives. Tap "Obstacles".';

  @override
  String get lt5 => 'Pick any obstacle.';

  @override
  String get lt6 => 'Tap the field to put one tile.';

  @override
  String get lt7 => 'Put 3 more next to it: fill the square.';

  @override
  String get lt8 => 'Done! Now save it.';

  @override
  String get lt9 => 'Give it a name and tap "Save".';

  @override
  String get lt10 => 'The template is ready! It is on the list now.';

  @override
  String get paramTableHint => 'Switch on what to ask about during an inspection.';

  @override
  String get paramTableHintOther => 'Switch on what to show on the card.';

  @override
  String get roundQueenHere => 'Queen is there';

  @override
  String roundQueenColor(String color) => 'Queen is there, ${color.toLowerCase()}';

  @override
  String roundFrames(int n) => n == 1 ? '1 seam of bees' : '$n seams of bees';

  @override
  String roundNote(String text) => 'Note: $text';

  @override
  String get roundYes => 'yes';

  @override
  String roundNoHive(int n) => 'There is no hive $n';

  @override
  String roundManyHives(int n) => 'Several hives are numbered $n. Say the full name';

  @override
  String get roundNotHeard => 'I did not catch that. Say it again';

  @override
  String roundReply(String hive, String what) => '$hive. Saved: $what';

  @override
  String roundReplyNoChange(String hive) => '$hive. No changes';

  @override
  String roundProgress(int done, int all) => 'Inspected today: $done of $all';

  @override
  String get roundPoint => 'Point at the label';

  @override
  String get roundFinish => 'Finish the round';

  @override
  String get roundSayNumber => 'or say the number in Ukrainian: «дванадцять»';

  @override
  String get roundByHand => 'Enter by hand';

  @override
  String get roundLastTime => 'Last time:';

  @override
  String get roundListening => 'Listening…';

  @override
  String get roundSayHint => 'Say in Ukrainian:\n«Матка є, сім вуличок, зберегти»\nor «без змін» (no changes)';

  @override
  String get roundSaySave => 'Say «зберегти» to save';

  @override
  String roundUnclear(String text) => 'Not understood: $text';

  @override
  String get roundNextSelf => 'The camera turns on by itself.\nGo to the next hive.';

  @override
  String get roundFix => 'Fix it';

  @override
  String get roundNoCamera => 'The camera is not available. Allow it in the phone settings.';

  @override
  String roundDoneCount(int n) => 'Round finished. Saved: ${n == 1 ? '1 hive' : '$n hives'}';

  @override
  String get settingsMore => 'More';

  @override
  String get lessonSheetTitle => 'What shall I show you?';

  @override
  String get lessonSheetNext => 'Done! What next?';

  @override
  String get lessonRound => 'Inspect by voice';

  @override
  String get voiceAskTitle => 'Do you want to record by voice?';

  @override
  String voiceAskText(int mb) => 'I will download $mb MB, once. Then it works without the internet.';

  @override
  String get voiceAskYes => 'Yes, download';

  @override
  String get voiceAskLater => 'Later';

  @override
  List<String> get guideRound => const [
        'After "Scan" point the phone at a label. The hive opens by itself.',
        'Now just speak. No taps needed.',
        'The app reads it back aloud and waits for the next hive.',
        'No labels? Say the hive number to the camera.',
      ];

  @override
  String get finEarned => 'Earned';

  @override
  String get finSpent => 'Spent';

  @override
  String get finLeft => 'Left';

  @override
  String get finShort => 'Short by';

  @override
  String get finAddExpense => 'Record an expense';

  @override
  String get finAddIncome => 'Record income';

  @override
  String get finWhere => 'Where the money went';

  @override
  String get finFrom => 'Where the money came from';

  @override
  String get finExpenseOne => 'Expense';

  @override
  String get finIncomeOne => 'Income';

  @override
  String get finSay => 'Say it';

  @override
  String get finShootReceipt => 'Scan a receipt';

  @override
  String get finOrType => 'or type it in';

  @override
  String get finSayExpense => '«цукор тисяча двісті» (in Ukrainian)';

  @override
  String get finSayIncome => '«мед п\'ять тисяч» (in Ukrainian)';

  @override
  String sayLike(String what) => 'Say, for example: $what';

  @override
  String sayAgain(String what) => 'I did not catch the amount. Say it like this: $what';

  @override
  String get sayUnavailable => 'Voice is not available on this device';

  @override
  String get finMoveMoney => 'Move money';

  @override
  String get finMoveHint => 'Took cash from the card? Move it to "Cash".';

  @override
  String get finSayPlusA => 'Earned ';

  @override
  String get finSayPlusB => ' more than spent.';

  @override
  String get finSayMinusA => 'Spent ';

  @override
  String get finSayMinusB => ' more than earned.';

  @override
  String get finSayEven => 'Spent as much as earned.';

  @override
  String get finSayNone => 'No records for this time.';

  @override
  String finSayMost(String name) => 'Most of it went on "$name": ';

  @override
  String get finChartPlus => 'Plus';

  @override
  String get finChartAnd => ' and ';

  @override
  String get finChartMinus => 'minus by month';

  @override
  String finUsual(String amount) => 'On average $amount';

  @override
  String get tplRowOfTen => 'Row of 10';

  @override
  String get mapWhatToPlace => 'What to place?';

  @override
  String get mapPickHive => 'Pick "Вулик".';

  @override
  String get roundWidget => 'Start a round';

  @override
  String roundWidgetDue(int n) => 'Due for inspection: $n';
}
