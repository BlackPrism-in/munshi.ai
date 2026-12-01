import 'package:flutter_test/flutter_test.dart';
import 'package:munshi/i18n.dart';
import 'package:munshi/setup_voice.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadI18n);

  String? pick(String step, String said) => parseSetupVoice(step, said).pick;

  test('business type from what people actually say', () {
    expect(pick('type', 'kirana ki dukaan hai'), 'retailer');
    expect(pick('type', 'मेरी किराना दुकान है'), 'retailer');
    expect(pick('type', 'hum dukaanon ko maal supply karte hain'), 'distributor');
    expect(pick('type', 'थोक का काम है'), 'wholesaler');
    expect(pick('type', 'আমার পাইকারি ব্যবসা'), 'wholesaler');
    expect(pick('type', 'factory hai, saaman banate hain'), 'manufacturer');
    expect(pick('type', 'Services'), 'services');
    expect(pick('type', 'kuch samajh nahi'), isNull);
  });

  test('team size from numbers or words', () {
    expect(pick('size', 'main akela chalata hoon'), 'micro');
    expect(pick('size', 'हम पांच लोग हैं'), 'small');
    expect(pick('size', '25 log'), 'medium');
    expect(pick('size', '50 se zyada, 3 branch'), 'large');
    expect(pick('size', 'बड़ी कंपनी है कई ब्रांच'), 'large');
    expect(pick('size', 'just me'), 'micro');
  });

  test('turnover band from lakh / crore amounts', () {
    expect(pick('turnover', '40 lakh se kam'), 'lt40l');
    expect(pick('turnover', 'करीब 20 लाख'), 'lt40l');
    expect(pick('turnover', '80 lakh'), '40l-1.5cr');
    expect(pick('turnover', 'dedh crore'), '40l-1.5cr');
    expect(pick('turnover', '3 करोड़'), '1.5-5cr');
    expect(pick('turnover', '5 crore se zyada'), 'gt5cr');
    expect(pick('turnover', '১০ কোটি'), 'gt5cr');
    expect(pick('turnover', 'pata nahi'), '');
    expect(pick('turnover', 'thoda bahut'), isNull);
  });

  test('yes / no, tools, UPI, GSTIN and the last step', () {
    expect(parseSetupVoice('gst', 'haan GST hai').yes, isTrue);
    expect(parseSetupVoice('gst', 'नहीं, GST नहीं है').yes, isFalse);
    expect(parseSetupVoice('gst', 'না').yes, isFalse);
    final f = parseSetupVoice('features', 'cashbook aur bill bhi chahiye');
    expect(f.add, {'cash', 'bills'});
    expect(parseSetupVoice('features', 'stock nahi chahiye').remove, {'stock'});
    expect(parseSetupVoice('features', 'theek hai aage').next, isTrue);
    expect(parseSetupVoice('upi', 'sharma at the rate okaxis').text, 'sharma@okaxis');
    expect(parseSetupVoice('upi', 'baad mein').later, isTrue);
    expect(parseSetupVoice('gstin', '27 aaaaa 1111 a1zw').text, '27AAAAA1111A1ZW');
    expect(parseSetupVoice('name', 'Rakesh Sharma.').text, 'Rakesh Sharma');
    expect(pick('start', 'purane khate ki photo se'), 'photo');
    expect(pick('start', 'खाली शुरू करो'), 'empty');
    expect(parseSetupVoice('done', 'haan shuru karo').yes, isTrue);
  });
}
