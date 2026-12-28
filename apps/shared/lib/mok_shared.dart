library mok_shared;

export 'src/api_base.dart';
export 'src/models.dart';
export 'src/loyalty_api.dart';
export 'src/partner_api.dart';
export 'src/rules.dart';
export 'src/theme.dart';
export 'src/widgets.dart';

/// عنوان دالة السيرفر على مشروع المسواك.
const String kLoyaltyBase = 'https://umfwnutgudjoayvarhpo.supabase.co/functions/v1/loyalty';

/// دخول البراند يمر من دالة المسواك نفسها.
const String kMasawakApiBase = 'https://umfwnutgudjoayvarhpo.supabase.co/functions/v1/api';
