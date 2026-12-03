import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sixam_mart/api/api_client.dart';

class GrowthSmartMenuService {
  final ApiClient apiClient;

  GrowthSmartMenuService({required this.apiClient});

  String _base(int storeId) =>
      '/api/v1/customer/marketer/stores/$storeId/smart-menu';

  Future<Response> getOverview(int storeId, {String? search}) async {
    final uri = search != null && search.trim().isNotEmpty
        ? '${_base(storeId)}/overview?search=${Uri.encodeQueryComponent(search.trim())}'
        : '${_base(storeId)}/overview';
    return apiClient.getData(uri, handleError: false);
  }

  Future<Response> createSection(int storeId,
      {required String name, String? nameEn}) async {
    return apiClient.postData(
      '${_base(storeId)}/sections',
      {'name': name, if (nameEn != null && nameEn.isNotEmpty) 'name_en': nameEn},
      handleError: false,
    );
  }

  Future<Response> updateSection(int storeId, int sectionId,
      {required String name, String? nameEn, int? expectedVersion}) async {
    return apiClient.putData(
      '${_base(storeId)}/sections/$sectionId',
      {
        'name': name,
        if (nameEn != null) 'name_en': nameEn,
        if (expectedVersion != null) 'expected_version': expectedVersion,
      },
      handleError: false,
    );
  }

  Future<Response> deleteSection(int storeId, int sectionId) async {
    return apiClient.deleteData(
      '${_base(storeId)}/sections/$sectionId',
      handleError: false,
    );
  }

  Future<Response> createItem(int storeId, Map<String, dynamic> body) async {
    return apiClient.postData(
      '${_base(storeId)}/items',
      body,
      handleError: false,
    );
  }

  Future<Response> updateItem(
      int storeId, int menuItemId, Map<String, dynamic> body) async {
    return apiClient.putData(
      '${_base(storeId)}/items/$menuItemId',
      body,
      handleError: false,
    );
  }

  Future<Response> toggleAvailability(
      int storeId, int menuItemId, bool isAvailable) async {
    return apiClient.postData(
      '${_base(storeId)}/items/$menuItemId/availability',
      {'is_available': isAvailable, '_method': 'PATCH'},
      handleError: false,
    );
  }

  Future<Response> uploadItemImage(
      int storeId, int menuItemId, XFile file) async {
    return apiClient.postMultipartData(
      '${_base(storeId)}/items/$menuItemId/image',
      {},
      [MultipartBody('image', file)],
      handleError: false,
    );
  }
}
