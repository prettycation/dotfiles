# RyTuneX profile audit

Reviewed the installed **1.6.2.0** against [v1.6.2](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Package.appxmanifest).
The [backup](../assets/RyTuneX/RyTuneX_Backup.reg) stores switches under
`HKLM\SOFTWARE\RyTuneX\Optimizations`. The [importer](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Views/SettingsPage.xaml.cs#L387-L442)
merges it and enumerates the resulting key, including any older entries.
Only DWORD 1 triggers the [toggle dispatcher](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizationOptions.cs).
Zero skips a toggle without undoing it. WindowsUpdatesMode uses a separate
string switch. No optimization import CLI was identified in the
[launch code](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/App.xaml.cs#L123) or manifest.

The Windows user hook applies only the five **Managed** rows to the current
SID on personal, persistent desktops. It never runs RyTuneX or imports the
file. Windows may ignore legacy taskbar values. No forced Explorer restart.
Edit the hook to change the desired values. Removing an entry stops management
and leaves its last value in place. Review the pinned handlers again before
changing this list or updating the backup.

The last column summarizes targets and reasons for exclusion. Follow each
handler for the full commands. Deferred entries have no effect through this hook.
The table describes intended operations, not proof of their success on a host.

| Option | Saved | Handler | Decision and principal effects |
| --- | --- | --- | --- |
| AutoComplete | 1 | [DisableAutoComplete](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L374) | Deferred. Deletes Append Completion and AutoSuggest |
| CrashDump | 1 | [EnableCrashDump](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L282) | Deferred. machine settings including CrashDumpEnabled |
| RemoteAssistance | 1 | [DisableRemoteAssistance](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L287) | Deferred. machine settings including fAllowToGetHelp |
| WindowShake | 1 | [DisableWindowShake](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L292) | Managed. Explorer\Advanced\DisallowShaking = 1 |
| TaskTimeouts | 0 | [AdjustTaskTimeouts](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L303) | Skipped at import |
| SystemProfile | 0 | [OptimizeSystemProfile](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L340) | Skipped at import |
| SysMain | 1 | [DisableSysMain](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L668) | Deferred. Stops SysMain and changes prefetch settings |
| Drivers | 1 | [ExcludeDrivers](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1503) | Deferred. machine settings including ExcludeWUDriversInQualityUpdate, value |
| ServiceHostSplitting | 0 | [DisableServiceHostSplitting](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L249) | Skipped at import |
| LegacyBootMenu | 1 | [EnableLegacyBootMenu](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L239) | Deferred. Changes BCD boot menu policy |
| Cortana | 1 | [DisableCortana](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L819) | Deferred. user and machine settings including IsDeviceSearchHistoryEnabled, AllowCortana, DisableWebSearch |
| StoreUpdates | 1 | [DisableStoreUpdates](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1070) | Deferred. user and machine settings including SilentInstalledAppsEnabled, DisableSoftLanding, PreInstalledAppsEnabled |
| AutomaticUpdates | 1 | None | No matching toggle. See WindowsUpdatesMode. |
| SmartScreen | 1 | [DisableSmartScreen](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1595) | Deferred. user and machine settings including SaveZoneInformation, ScanWithAntiVirus, ShellSmartScreenLevel |
| AdvertisingID | 1 | [DisableAdvertisingID](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1146) | Deferred. user and machine settings including Enabled, DisabledByGroupPolicy |
| BluetoothAdvertising | 1 | [DisableBluetoothAdvertising](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1152) | Deferred. machine settings including AllowAdvertising |
| NewsAndInterests | 1 | [DisableNewsAndInterests](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1117) | Managed. Feeds\ShellFeedsTaskbarViewMode = 2 |
| TailoredExperiences | 1 | [DisableTailoredExperiences](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1129) | Deferred. user settings including DisableTailoredExperiencesWithDiagnosticData, TailoredExperiencesWithDiagnosticDataEnabled |
| SpotlightFeatures | 1 | [DisableSpotlightFeatures](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1122) | Deferred. user settings including RotatingLockScreenOverlayEnabled, RotatingLockScreenEnabled, DisableWindowsSpotlightFeatures |
| CloudOptimizedContent | 1 | [DisableCloudOptimizedContent](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1136) | Deferred. machine settings including DisableCloudOptimizedContent |
| FeedbackNotifications | 1 | [DisableFeedbackNotifications](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1141) | Deferred. machine settings including DoNotShowFeedbackNotifications |
| TelemetryServices | 1 | [DisableTelemetryServices](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L455) | Deferred. Stops six services and changes policies and scheduled tasks |
| EdgeTelemetry | 1 | [DisableEdgeTelemetry](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1776) | Deferred. user and machine settings including PersonalizationReportingEnabled, UserFeedbackAllowed |
| VisualStudioTelemetry | 1 | [DisableVisualStudioTelemetry](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1856) | Deferred. user and machine settings including TurnOffSwitch, DisableFeedbackDialog, DisableEmailInput |
| NvidiaTelemetry | 1 | [DisableNvidiaTelemetry](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1904) | Deferred. Disables driver telemetry services or tasks |
| ChromeTelemetry | 1 | [DisableChromeTelemetry](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1926) | Deferred. machine settings including MetricsReportingEnabled, ChromeCleanupReportingEnabled, ChromeCleanupEnabled |
| FirefoxTelemetry | 1 | [DisableFirefoxTelemetry](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1944) | Deferred. Changes policies and disables the default browser agent task |
| ActivityFeed | 1 | [DisableActivityFeed](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1216) | Deferred. machine settings including EnableActivityFeed |
| Cdp | 1 | [DisableCdp](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1221) | Deferred. machine settings including EnableCdp |
| DiagnosticsToast | 1 | [DisableDiagnosticsToast](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1225) | Deferred. user settings including ShowedToastAtLevel |
| OnlineSpeechPrivacy | 1 | [DisableOnlineSpeechPrivacy](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1231) | Deferred. user settings including HasAccepted |
| Biometrics | 1 | [DisableBiometrics](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1370) | Deferred. machine settings including Enabled |
| HandwritingDataSharing | 1 | [DisableHandwritingDataSharing](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1162) | Deferred. machine settings including PreventHandwritingDataSharing |
| TextInputDataCollection | 1 | [DisableTextInputDataCollection](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1167) | Deferred. machine settings including AllowLinguisticDataCollection |
| SafeSearchMode | 1 | [DisableSafeSearchMode](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1177) | Deferred. user settings including SafeSearchMode |
| ActivityUploads | 1 | [DisableActivityUploads](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1182) | Deferred. machine settings including UploadUserActivities |
| ClipboardSync | 1 | [DisableClipboardSync](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1187) | Deferred. machine settings including AllowCrossDeviceClipboard |
| MessageSync | 1 | [DisableMessageSync](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1192) | Deferred. machine settings including AllowMessageSync |
| SettingSync | 1 | [DisableSettingSync](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1197) | Deferred. machine settings including DisableCredentialsSettingSync, DisableCredentialsSettingSyncUserOverride, DisableApplicationSettingSync |
| VoiceActivation | 1 | [DisableVoiceActivation](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1205) | Deferred. machine settings including LetAppsActivateWithVoice |
| FindMyDevice | 1 | [DisableFindMyDevice](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1210) | Deferred. machine settings including AllowFindMyDevice, LocationSyncEnabled |
| SMBv1 | 1 | [DisableSMBAsync](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L775) | Deferred. LanmanServer\Parameters\SMB1 = 0. Does not select SMBv2 |
| WindowsDarkMode | 1 | [EnableWindowsDarkMode](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L709) | Deferred. Changes user and system themes and restarts Explorer |
| HomeGroup | 1 | [DisableHomeGroup](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L636) | Deferred. Stops and disables HomeGroup services |
| PrintService | 1 | [DisablePrintService](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L656) | Deferred. Stops and disables Spooler |
| ErrorReporting | 1 | [DisableErrorReporting](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L785) | Deferred. Changes WER settings and stops services |
| GameBar | 1 | [DisableGameBar](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1380) | Deferred. user and machine settings including AppCaptureEnabled, AudioCaptureEnabled, CursorCaptureEnabled |
| MyPeople | 1 | [DisableMyPeople](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1493) | Managed. Explorer\Advanced\People\PeopleBand = 0 |
| SensorServices | 1 | [DisableSensorServices](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1109) | Deferred. Stops and disables sensor services |
| WindowsInk | 1 | [DisableWindowsInk](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1527) | Deferred. user and machine settings including AllowWindowsInkWorkspace, AllowSuggestedAppsInWindowsInkWorkspace, EnableInkingWithTouch |
| FaxService | 1 | [DisableFaxService](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1568) | Deferred. Stops and disables Fax |
| InsiderService | 1 | [DisableInsiderService](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1584) | Deferred. Stops wisvc and changes preview policies |
| CloudClipboard | 1 | [DisableCloudClipboard](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1619) | Deferred. user and machine settings including AllowClipboardHistory, AllowCrossDeviceClipboard, EnableClipboardHistory |
| StickyKeys | 1 | [DisableStickyKeys](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1635) | Deferred. Replaces accessibility flags for StickyKeys, ToggleKeys and FilterKeys |
| EndTask | 1 | [EnableEndTask](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1969) | Managed. Explorer\Advanced\TaskbarDeveloperSettings\TaskbarEndTask = 1 |
| ClassicContextMenu | 1 | [EnableClassicContextMenu](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L734) | Deferred. Creates CLSID override and restarts Explorer |
| RecommendedSectionStartMenu | 1 | [DisableRecommendedSectionStartMenu](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L191) | Deferred. Changes education environment and Start policies |
| TaskbarToLeft | 0 | [AlignTaskbarToLeft](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1683) | Skipped at import |
| SnapAssist | 1 | [DisableSnapAssist](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1693) | Deferred. Changes snap flyouts, snap bar and docking together |
| Widgets | 1 | [DisableWidgets](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1707) | Deferred. Combines taskbar and machine feeds policies |
| Chat | 1 | [DisableChat](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1721) | Managed. Explorer\Advanced\TaskbarMn = 0 |
| Stickers | 1 | [DisableStickers](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1751) | Deferred. Deletes EnableStickers |
| EdgeDiscoverBar | 1 | [DisableEdgeDiscoverBar](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1762) | Deferred. user and machine settings including HubsSidebarEnabled, WebWidgetAllowed |
| CoPilotAI | 1 | [DisableCoPilotAI](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1808) | Deferred. Changes policies, region JSON and services, attempts file removal and restarts Explorer |
| WindowsRecall | 1 | [DisableWindowsRecall](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L141) | Deferred. Changes policies, services, tasks, optional features and packages |
| SpellingAndTypingFeatures | 1 | [DisableSpellingAndTypingFeatures](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1541) | Deferred. user settings including EnableAutocorrection, EnableSpellchecking, InsightsEnabled |
| OptimizeNTFS | 1 | [EnableOptimizeNTFS](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L225) | Deferred. Changes fsutil behavior and NTFS tuning |
| QuickAccessHistory | 1 | [DisableQuickAccessHistory](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1402) | Deferred. Also changes Explorer, feeds and File History policies |
| InputPersonalization | 1 | [DisableInputPersonalization](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1172) | Deferred. machine settings including AllowInputPersonalization |
| WindowsAI | 1 | [DisableWindowsAI](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L8) | Deferred. Changes policies, removes AI components and restarts Explorer |
| WindowsUpdatesMode | Disabled | [SetWindowsUpdatesDisabled](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1017) | Deferred. Disables updates via policies, services and scheduled tasks |
