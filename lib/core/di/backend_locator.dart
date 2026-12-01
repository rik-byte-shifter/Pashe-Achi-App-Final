import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../../data/datasources/auth_local_data_source.dart';
import '../../data/datasources/auth_remote_data_source.dart';
import '../../data/datasources/sos_local_data_source.dart';
import '../../data/datasources/sos_remote_data_source.dart';
import '../../data/repositories/fastapi_auth_repository.dart';
import '../../data/repositories/fastapi_community_safety_repositories.dart';
import '../../data/repositories/fastapi_hazard_repository.dart';
import '../../data/repositories/fastapi_sos_repository.dart';
import '../../data/repositories/repositories.dart';
import '../../services/notifications/push_delivery_provider.dart';
import '../auth/token_storage.dart';
import '../network/api_client.dart';
import '../network/connectivity_service.dart';
import '../network/ws_client.dart';
import '../storage/app_database.dart';

/// Dependency container compatible with Provider / MultiProvider.
class BackendLocator {
  BackendLocator._();
  static final BackendLocator instance = BackendLocator._();

  late final TokenStorage tokenStorage = SecureTokenStorage();
  late final ConnectivityService connectivity = DeviceConnectivityService();
  late final AppDatabase database = AppDatabase();
  late final ApiClient apiClient = ApiClient(
    tokenStorage: tokenStorage,
    connectivity: connectivity,
    onSessionExpired: () => authRepository.handleSessionExpired(),
  );
  late final WsClient wsClient = WebSocketChannelClient(
    tokenStorage: tokenStorage,
    refreshToken: () => apiClient.get<Map<String, dynamic>>('/auth/me'),
  );
  late final FastApiAuthRepository authRepository = FastApiAuthRepository(
    remote: AuthRemoteDataSource(apiClient),
    local: AuthLocalDataSource(tokenStorage: tokenStorage, database: database),
  );
  late final SosRepository sosRepository = FastApiSosRepository(
    remote: SosRemoteDataSource(apiClient),
    local: SosLocalDataSource(database),
  );
  late final AlertRepository alertRepository = FastApiAlertRepository(apiClient);
  late final ChatRepository chatRepository = FastApiChatRepository(apiClient);
  late final ContactRepository contactRepository = FastApiContactRepository(apiClient);
  late final HazardRepository hazardRepository = FastApiHazardRepository(apiClient);
  late final NotificationRepository notificationRepository = FastApiNotificationRepository(apiClient);
  late final SafetyRepository safetyRepository = FastApiSafetyRepository(apiClient);
  late final UserRepository userRepository = FastApiUserRepository(apiClient);
  late final PushDeliveryProvider pushDeliveryProvider = PashePushDeliveryProvider(
    wsClient: wsClient,
  );

  List<SingleChildWidget> get providers => [
        Provider<TokenStorage>.value(value: tokenStorage),
        Provider<ConnectivityService>.value(value: connectivity),
        Provider<AppDatabase>.value(value: database),
        Provider<ApiClient>.value(value: apiClient),
        Provider<WsClient>.value(value: wsClient),
        Provider<AuthRepository>.value(value: authRepository),
        Provider<UserRepository>.value(value: userRepository),
        Provider<SosRepository>.value(value: sosRepository),
        Provider<AlertRepository>.value(value: alertRepository),
        Provider<ChatRepository>.value(value: chatRepository),
        Provider<ContactRepository>.value(value: contactRepository),
        Provider<HazardRepository>.value(value: hazardRepository),
        Provider<NotificationRepository>.value(value: notificationRepository),
        Provider<SafetyRepository>.value(value: safetyRepository),
        Provider<PushDeliveryProvider>.value(value: pushDeliveryProvider),
      ];
}
