import 'i18n.dart';

/// What the phone's notifications say, since Android writes them when the app is closed.
Map<String, String> alertWords() => {
      'ringChannel': t('New orders'),
      'newsChannel': t('Other updates'),
      'open': t('Open the app to answer'),
      'title_new_order': t('New order'),
      'title_stock_check': t('Do you have these tyres?'),
      'title_order_changed': t('Order changed'),
      'title_order_cancelled': t('Order cancelled'),
      'title_change_request': t('Return request'),
      'title_booking': t('New booking'),
      'title_payment_received': t('Customer has paid'),
      'title_payout': t('Payment sent to your bank'),
      'title_warranty': t('News about a warranty claim'),
      'openNews': t('Open the app to see'),
      'title_test': t('Test ring'),
    };
