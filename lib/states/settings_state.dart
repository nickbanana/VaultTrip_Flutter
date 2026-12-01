class SettingsState {
  final bool isLoading;
  final String? vaultPath;
  const SettingsState({this.isLoading = true, this.vaultPath});

  SettingsState copyWith({bool? isLoading, String? vaultPath}) {
    return SettingsState(
      isLoading: isLoading ?? this.isLoading,
      vaultPath: vaultPath ?? this.vaultPath,
    );
  }
}
