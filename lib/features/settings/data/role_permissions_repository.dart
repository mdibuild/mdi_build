import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/role_permissions.dart';
import '../../../core/services/supabase_service.dart';

class RolePermissionsRepository {
  RolePermissionsRepository({SupabaseClient? client})
      : _client = client ?? SupabaseService.client;

  final SupabaseClient _client;

  Future<RolePermissions> fetch(String companyId) async {
    final rows = await _client
        .from('role_permissions')
        .select('role, module, level')
        .eq('company_id', companyId);
    return RolePermissions.fromRows(List<Map<String, dynamic>>.from(rows));
  }

  Future<void> setLevel({
    required String companyId,
    required String role,
    required String module,
    required PermissionLevel level,
  }) async {
    await _client.from('role_permissions').upsert({
      'company_id': companyId,
      'role': role,
      'module': module,
      'level': level.dbValue,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'company_id,role,module');
  }
}
