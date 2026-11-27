import '../models/app_settings.dart';
import 'places_service.dart';

enum AlertKind { sos, liveUpdate, safe, duress, test, walkStart, walkArrived, nearbyHelp, lowBattery }

/// Everything a message template may need.
class MessageData {
  MessageData({
    required this.name,
    required this.time,
    this.reason,
    this.mapsLink,
    this.accuracyMeters,
    this.battery,
    this.updateNumber,
    this.destination,
    this.eta,
    this.nearby,
  });

  final String name;
  final String time;
  final String? reason;
  final String? mapsLink;
  final double? accuracyMeters;
  final int? battery;
  final int? updateNumber;
  final String? destination;
  final String? eta;
  final NearbyHelp? nearby;

  String get acc => accuracyMeters != null ? ' (+/-${accuracyMeters!.round()}m)' : '';
}

/// SMS templates in English, Hindi and Kannada.
///
/// English stays plain ASCII (160 chars per SMS segment). Hindi/Kannada use
/// Unicode, which allows only 70 chars per segment, so those alerts cost
/// roughly 3-4 SMS each. Links, numbers and place names stay in English.
///
/// Translations should be proof-read by a native speaker before release.
class AlertMessages {
  AlertMessages._();

  static String render(AlertKind kind, SmsLanguage lang, MessageData d) {
    switch (lang) {
      case SmsLanguage.english:
        return _english(kind, d);
      case SmsLanguage.hindi:
        return _hindi(kind, d);
      case SmsLanguage.kannada:
        return _kannada(kind, d);
    }
  }

  // ───────────────────────────────────────── English

  static String _english(AlertKind kind, MessageData d) {
    final loc = d.mapsLink == null ? 'Location unavailable' : 'Location: ${d.mapsLink}${d.acc}';
    final bat = d.battery != null ? ' Battery ${d.battery}%.' : '';
    final dest = d.destination ?? 'their destination';
    switch (kind) {
      case AlertKind.sos:
        return 'SOS! ${d.name} may be in danger${d.reason != null ? ' (${d.reason})' : ''}. '
            '$loc. Time ${d.time}.$bat Call 112 now and give police this location. - Fox-Hound';
      case AlertKind.liveUpdate:
        return 'Fox-Hound live update #${d.updateNumber ?? 1} for ${d.name}. $loc. Time ${d.time}.$bat';
      case AlertKind.safe:
        return '${d.name} has marked themselves SAFE at ${d.time}. Sorry for the alarm. - Fox-Hound';
      case AlertKind.duress:
        return 'SILENT ALERT: ${d.name} entered their duress code at ${d.time} and may NOT be safe. '
            '$loc. Live updates continue. Do not call them; contact police (112). - Fox-Hound';
      case AlertKind.walkStart:
        return '${d.name} started a Fox-Hound Safe Walk to $dest, expected by ${d.eta ?? 'soon'}. $loc. '
            'You will get an SOS automatically if they do not check in.';
      case AlertKind.walkArrived:
        return '${d.name} reached $dest safely at ${d.time}. - Fox-Hound';
      case AlertKind.nearbyHelp:
        return 'Nearest help to ${d.name} right now. ${_places(d, 'Police', 'Hospital', 'away')}. '
            'Tell police (112) this is the closest station. - Fox-Hound';
      case AlertKind.lowBattery:
        return 'Fox-Hound: ${d.name}\'s phone battery is at ${d.battery ?? '?'}%. Last known $loc '
            'at ${d.time}. If you cannot reach them later, this is where they were.';
      case AlertKind.test:
        return 'Test from Fox-Hound: ${d.name} added you as an emergency contact. '
            'If they are ever in danger you will get an SMS with their live location.';
    }
  }

  // ───────────────────────────────────────── Hindi

  static String _hindi(AlertKind kind, MessageData d) {
    final loc = d.mapsLink == null ? 'स्थान उपलब्ध नहीं' : 'स्थान: ${d.mapsLink}${d.acc}';
    final bat = d.battery != null ? ' बैटरी ${d.battery}%.' : '';
    final dest = d.destination ?? 'अपनी मंज़िल';
    switch (kind) {
      case AlertKind.sos:
        return 'SOS! ${d.name} खतरे में हो सकते हैं${d.reason != null ? ' (${d.reason})' : ''}। '
            '$loc. समय ${d.time}.$bat तुरंत 112 पर कॉल करें और पुलिस को यह स्थान बताएं। - Fox-Hound';
      case AlertKind.liveUpdate:
        return 'Fox-Hound लाइव अपडेट #${d.updateNumber ?? 1}: ${d.name}. $loc. समय ${d.time}.$bat';
      case AlertKind.safe:
        return '${d.name} ने ${d.time} पर बताया है कि वे सुरक्षित हैं। गलत अलार्म के लिए क्षमा करें। - Fox-Hound';
      case AlertKind.duress:
        return 'गुप्त अलर्ट: ${d.name} ने ${d.time} पर खतरे वाला कोड डाला है, वे सुरक्षित नहीं हो सकते। '
            '$loc. लाइव अपडेट जारी हैं। उन्हें कॉल न करें; 112 पर पुलिस से संपर्क करें। - Fox-Hound';
      case AlertKind.walkStart:
        return '${d.name} ने $dest के लिए Fox-Hound सेफ वॉक शुरू की है, ${d.eta ?? 'जल्द'} तक पहुँचना है। $loc. '
            'समय पर चेक-इन न करने पर आपको अपने आप SOS मिलेगा।';
      case AlertKind.walkArrived:
        return '${d.name} ${d.time} पर सुरक्षित $dest पहुँच गए हैं। - Fox-Hound';
      case AlertKind.nearbyHelp:
        return '${d.name} के पास निकटतम मदद: ${_places(d, 'पुलिस', 'अस्पताल', 'दूर')}। '
            'पुलिस (112) को बताएं कि यह सबसे नज़दीकी थाना है। - Fox-Hound';
      case AlertKind.lowBattery:
        return 'Fox-Hound: ${d.name} के फ़ोन की बैटरी ${d.battery ?? '?'}% है। आखिरी $loc, समय ${d.time}। '
            'अगर बाद में संपर्क न हो पाए, तो वे यहीं थे।';
      case AlertKind.test:
        return 'Fox-Hound टेस्ट: ${d.name} ने आपको आपातकालीन संपर्क बनाया है। '
            'खतरे में होने पर आपको उनकी लाइव लोकेशन के साथ SMS मिलेगा।';
    }
  }

  // ───────────────────────────────────────── Kannada

  static String _kannada(AlertKind kind, MessageData d) {
    final loc = d.mapsLink == null ? 'ಸ್ಥಳ ಲಭ್ಯವಿಲ್ಲ' : 'ಸ್ಥಳ: ${d.mapsLink}${d.acc}';
    final bat = d.battery != null ? ' ಬ್ಯಾಟರಿ ${d.battery}%.' : '';
    final dest = d.destination ?? 'ತಮ್ಮ ಸ್ಥಳ';
    switch (kind) {
      case AlertKind.sos:
        return 'SOS! ${d.name} ಅಪಾಯದಲ್ಲಿರಬಹುದು${d.reason != null ? ' (${d.reason})' : ''}. '
            '$loc. ಸಮಯ ${d.time}.$bat ತಕ್ಷಣ 112 ಗೆ ಕರೆ ಮಾಡಿ ಪೊಲೀಸರಿಗೆ ಈ ಸ್ಥಳವನ್ನು ತಿಳಿಸಿ. - Fox-Hound';
      case AlertKind.liveUpdate:
        return 'Fox-Hound ಲೈವ್ ಅಪ್ಡೇಟ್ #${d.updateNumber ?? 1}: ${d.name}. $loc. ಸಮಯ ${d.time}.$bat';
      case AlertKind.safe:
        return 'ಸಮಯ ${d.time}: ${d.name} ಅವರು ಸುರಕ್ಷಿತವಾಗಿದ್ದಾರೆ. ತಪ್ಪು ಎಚ್ಚರಿಕೆಗೆ ಕ್ಷಮಿಸಿ. - Fox-Hound';
      case AlertKind.duress:
        return 'ರಹಸ್ಯ ಎಚ್ಚರಿಕೆ: ${d.name} ಅವರು ಅಪಾಯದ ಕೋಡ್ ನಮೂದಿಸಿದ್ದಾರೆ (ಸಮಯ ${d.time}), ಅವರು ಸುರಕ್ಷಿತವಾಗಿಲ್ಲದಿರಬಹುದು. '
            '$loc. ಲೈವ್ ಅಪ್ಡೇಟ್ ಮುಂದುವರಿಯುತ್ತದೆ. ಅವರಿಗೆ ಕರೆ ಮಾಡಬೇಡಿ; 112 ಗೆ ಪೊಲೀಸರನ್ನು ಸಂಪರ್ಕಿಸಿ. - Fox-Hound';
      case AlertKind.walkStart:
        return '${d.name} ಅವರು $dest ಗೆ Fox-Hound ಸೇಫ್ ವಾಕ್ ಆರಂಭಿಸಿದ್ದಾರೆ, ${d.eta ?? 'ಶೀಘ್ರದಲ್ಲೇ'} ಒಳಗೆ ತಲುಪಬೇಕು. $loc. '
            'ಸಮಯಕ್ಕೆ ಚೆಕ್-ಇನ್ ಮಾಡದಿದ್ದರೆ ನಿಮಗೆ ಸ್ವಯಂಚಾಲಿತವಾಗಿ SOS ಬರುತ್ತದೆ.';
      case AlertKind.walkArrived:
        return '${d.name} ಅವರು $dest ಅನ್ನು ಸುರಕ್ಷಿತವಾಗಿ ತಲುಪಿದ್ದಾರೆ (ಸಮಯ ${d.time}). - Fox-Hound';
      case AlertKind.nearbyHelp:
        return '${d.name} ಅವರಿಗೆ ಹತ್ತಿರದ ಸಹಾಯ: ${_places(d, 'ಪೊಲೀಸ್', 'ಆಸ್ಪತ್ರೆ', 'ದೂರ')}. '
            'ಇದು ಹತ್ತಿರದ ಠಾಣೆ ಎಂದು ಪೊಲೀಸರಿಗೆ (112) ತಿಳಿಸಿ. - Fox-Hound';
      case AlertKind.lowBattery:
        return 'Fox-Hound: ${d.name} ಅವರ ಫೋನ್ ಬ್ಯಾಟರಿ ${d.battery ?? '?'}% ಇದೆ. ಕೊನೆಯ $loc (ಸಮಯ ${d.time}). '
            'ನಂತರ ಸಂಪರ್ಕ ಸಿಗದಿದ್ದರೆ, ಅವರು ಇಲ್ಲೇ ಇದ್ದರು.';
      case AlertKind.test:
        return 'Fox-Hound ಪರೀಕ್ಷೆ: ${d.name} ಅವರು ನಿಮ್ಮನ್ನು ತುರ್ತು ಸಂಪರ್ಕವಾಗಿ ಸೇರಿಸಿದ್ದಾರೆ. '
            'ಅವರು ಅಪಾಯದಲ್ಲಿದ್ದರೆ ಅವರ ಲೈವ್ ಸ್ಥಳದೊಂದಿಗೆ ನಿಮಗೆ SMS ಬರುತ್ತದೆ.';
    }
  }

  static String _places(MessageData d, String policeWord, String hospitalWord, String awayWord) {
    final police = d.nearby?.police;
    final hospital = d.nearby?.hospital;
    return [
      if (police != null) '$policeWord: ${police.name}, ${police.distanceText} $awayWord ${police.mapsLink}',
      if (hospital != null) '$hospitalWord: ${hospital.name}, ${hospital.distanceText} $awayWord ${hospital.mapsLink}',
    ].join('. ');
  }
}
