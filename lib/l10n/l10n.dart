import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

// ignore_for_file: type=lint

/// Standalone Chinese-only application localizations.
class AppLocalizations {
  const AppLocalizations([this.localeName = 'zh']);

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  static const List<Locale> supportedLocales = <Locale>[Locale('zh')];

  String get rule => '规则';

  String get rules => '规则';

  String get global => '全局';

  String get direct => '直连';

  String get dashboard => '仪表盘';

  String get proxies => '代理';

  String get profile => '配置';

  String get profiles => '配置';

  String get tools => '工具';

  String get logs => '日志';

  String get resources => '资源';

  String get trafficUsage => '流量统计';

  String get networkSpeed => '网络速度';

  String get outboundMode => '出站模式';

  String get serviceStatus => '服务状态';

  String get serviceRestricted => '访问受限';

  String get serviceAvailable => '可用';

  String get serviceUnavailable => '不可用';

  String get serviceFailed => '检测失败';

  String get serviceDisallowedIsp => '不允许的 ISP';

  String get serviceBlocked => '已被封禁';

  String get serviceUnsupportedRegion => '地区不支持';

  String get serviceOriginalsOnly => '仅限自制内容';

  String get serviceComingSoon => '即将上线';

  String get servicePending => '待检测';

  String get serviceManage => '管理服务';

  String get serviceCheckAll => '全部检测';

  String get upload => '上传';

  String get download => '下载';

  String get usedTraffic => '已用流量';

  String get totalTraffic => '总流量';

  String get expireTime => '到期时间';

  String get nullProfileDesc => '添加一个配置文件后即可开始使用';

  String get settings => '设置';

  String get language => '语言';

  String get defaultText => '默认';

  String get more => '更多';

  String get other => '其他';

  String get about => '关于';

  String get en => '英语';

  String get es => '西班牙语';

  String get fr => '法语';

  String get ja => '日语';

  String get ko => '韩语';

  String get ru => '俄语';

  String get zhCN => '中文简体';

  String get theme => '主题';

  String get extend => '扩展';

  String get runtimeConfig => '运行时配置';

  String get allowLan => '局域网代理';

  String get tun => '虚拟网卡';

  String get tunDesc => '虚拟网卡仅在管理员模式生效。';

  String get minimizeOnExit => '退出时最小化';

  String get autoLaunch => '自启动';

  String get silentLaunch => '静默启动';

  String get autoRun => '自动运行';

  String get autoRunDesc => '自动运行会在打开应用时启动代理。';

  String get logcat => '日志捕获';

  String get logcatDesc => '关闭日志捕获会隐藏日志入口。';

  String get autoCheckUpdate => '自动检查更新';

  String get checkCertificate => '校验 TLS 证书';

  String get checkCertificateDesc => '关闭证书校验后，订阅和备份可能遭中间人攻击。';

  String get accessControl => '访问控制';

  String get edit => '编辑';

  String get confirm => '确定';

  String get update => '更新';

  String get add => '添加';

  String get save => '保存';

  String get delete => '删除';

  String get seconds => '秒';

  String get qrcode => '二维码';

  String get qrcodeDesc => '扫描二维码获取配置文件';

  String get url => 'URL';

  String get link => '链接';

  String get file => '文件';

  String get name => '名称';

  String get profileNameNullValidationDesc => '请输入配置名称';

  String get rename => '重命名';

  String get profileUrlNullValidationDesc => '请输入配置URL';

  String get profileUrlInvalidValidationDesc => '请输入有效配置URL';

  String get autoUpdate => '自动更新';

  String get autoUpdateInterval => '自动更新间隔';

  String get profileAutoUpdateIntervalNullValidationDesc => '请输入自动更新间隔时间';

  String get profileAutoUpdateIntervalInvalidValidationDesc => '请输入有效间隔时间格式';

  String get themeMode => '主题模式';

  String get themeColor => '主题色彩';

  String get preview => '预览';

  String get auto => '自动';

  String get light => '浅色';

  String get dark => '深色';

  String get importFromLink => '从链接导入';

  String get sendFromPhone => '从手机发送';

  String get sendFromPhoneTip => '用手机相机扫描二维码，在打开的页面里粘贴链接。两台设备需要连在同一个网络。';

  String get sendFromPhoneNoNetwork => '这台设备没有连接局域网';

  String get sendFromPhonePermissionDenied =>
      '从手机接收链接需要「附近的设备」权限，FlClash 才能访问局域网。请在应用设置中开启。';

  String get sendFromPhonePageTitle => '把链接发送到 FlClash';

  String get sendFromPhonePageHint => '订阅链接或代理分享链接';

  String get send => '发送';

  String get sendFromPhonePageSent => '已发送，请在另一台设备上确认导入。';

  String get sendFromPhoneConfirmTitle => '导入手机发来的链接？';

  String get shareQrcodeTip => '在另一台设备上用 FlClash 扫码即可导入此配置。';

  String get qrcodeTooLongTip => '链接过长，无法生成二维码，请改用“复制链接”。';

  String get submit => '提交';

  String createProfileFromUrlTip(Object url) {
    return '是否要通过 $url 创建配置？';
  }

  String get create => '创建';

  String get pleaseUploadValidQrcode => '请上传有效的二维码';

  String get blacklistMode => '黑名单模式';

  String get whitelistMode => '白名单模式';

  String get selectAll => '全选';

  String get cancelSelectAll => '取消全选';

  String get appAccessControl => '应用访问控制';

  String get accessControlAllowDesc => '只允许选中应用进入VPN';

  String get accessControlNotAllowDesc => '选中应用将会被排除在VPN之外';

  String get accessControlDisabledDesc => '应用访问控制已关闭';

  String accessControlSelectedCount(num count) {
    return '已选 $count';
  }

  String get port => '端口';

  String get logLevel => '日志等级';

  String get show => '显示';

  String get exit => '退出';

  String get systemProxy => '系统代理';

  String get safeMode => '安全模式';

  String safeModeAppTitle(Object appName) {
    return '$appName（安全模式）';
  }

  String get project => '项目';

  String get core => '内核';

  String get tabAnimation => '选项卡动画';

  String get desc => '基于ClashMeta的多平台代理客户端，简单易用，开源无广告。';

  String get startVpn => '正在启动VPN…';

  String get stopVpn => '正在停止VPN…';

  String get localNetworkDeniedTip => '本地网络权限被拒绝：已改用 gvisor 栈，局域网无法访问。';

  String get compatible => '兼容模式';

  String get notSelectedTip => '当前代理组无法选中';

  String get changeProxyFailedTip => '切换代理失败，已恢复上一次的选择';

  String get databaseWriteFailedTip => '保存更改失败，已回滚';

  String get tip => '提示';

  String get account => '账号';

  String get backup => '备份';

  String get backupSuccess => '备份成功';

  String get noInfo => '暂无信息';

  String get pleaseBindWebDAV => '请绑定WebDAV';

  String get bind => '绑定';

  String get connectivity => '连通性：';

  String get webDAVConfiguration => 'WebDAV配置';

  String get address => '地址';

  String get addressTip => '请输入有效的WebDAV地址';

  String get password => '密码';

  String get authentication => '认证';

  String get authenticationSystemProxyDesc => '认证启用时，系统代理不生效。';

  String get checkUpdate => '检查更新';

  String get discoverNewVersion => '发现新版本';

  String get checkUpdateError => '当前应用已经是最新版了';

  String get goDownload => '前往下载';

  String get unknown => '未知';

  String get country => '区域';

  String get search => '搜索';

  String get allowBypass => '允许应用绕过VPN';

  String get externalController => '外部控制器';

  String get externalControllerDesc => '外部控制器开启后，可通过 9090 端口控制内核。';

  String get externalControllerSecret => '外部控制器密钥';

  String get ipv6Desc => '开启 IPv6 后才会接收 IPv6 流量。';

  String get app => '应用';

  String get general => '常规';

  String get startupAndBackground => '启动与后台';

  String get requestsAndUpdates => '请求与更新';

  String get logsAndDiagnostics => '日志与诊断';

  String get userAgent => '用户代理';

  String get unifiedDelay => '统一延迟';

  String get tcpConcurrent => 'TCP并发';

  String get geodataLoader => 'Geo低内存模式';

  String get requests => '请求';

  String get recentRequests => '最近请求';

  String get alwaysFindProcess => '始终查找进程';

  String get init => '初始化';

  String get infiniteTime => '长期有效';

  String get connections => '连接';

  String get liveConnections => '实时连接';

  String get inbound => '入站';

  String get intranetIP => '内网 IP';

  String get view => '查看';

  String get cut => '剪切';

  String get copy => '复制';

  String get clipboardWriteFailed => '无法复制到剪贴板，所选内容可能过大';

  String get paste => '粘贴';

  String get testUrl => '测速链接';

  String get delayTestTimeout => '延迟测试超时';

  String get sync => '同步';

  String get exclude => '从最近任务中隐藏';

  String get compact => '紧凑';

  String get tab => '标签页';

  String get list => '列表';

  String get delay => '延迟';

  String get style => '风格';

  String get size => '尺寸';

  String get sort => '排序';

  String get columns => '列数';

  String get proxyGroup => '策略组';

  String get go => '前往';

  String get externalLink => '外部链接';

  String get otherContributors => '其他贡献者';

  String get appIconDesign => '应用图标设计';

  String get autoCloseConnections => '自动关闭连接';

  String get onlyStatisticsProxy => '仅统计代理流量';

  String get showNotificationStopAction => '通知栏显示停止按钮';

  String get pureBlackMode => '纯黑模式';

  String get sidebar => '侧边栏';

  String get backgroundBlur => '背景模糊';

  String get liquidGlass => '液态玻璃';

  String get keepAliveIntervalDesc => 'TCP保持活动间隔';

  String get entries => '个条目';

  String get local => '本地';

  String get remote => '远程';

  String get mode => '模式';

  String get time => '时间';

  String get source => '来源';

  String get action => '操作';

  String get intelligentSelected => '智能选择';

  String get clipboardImport => '剪贴板导入';

  String get clipboardNoPackageNames => '剪贴板中没有有效的包名';

  String get clipboardExport => '导出剪贴板';

  String get layout => '布局';

  String get tight => '紧凑';

  String get standard => '标准';

  String get ultra => '极致';

  String get loose => '宽松';

  String get profilesSort => '配置排序';

  String get start => '启动';

  String get runTime => '运行时长';

  String get stop => '暂停';

  String get key => '键';

  String get value => '值';

  String get options => '选项';

  String get enabled => '已开启';

  String get disabled => '已关闭';

  String get loopback => 'UWP 回环解锁';

  String get providers => '外部资源';

  String get proxyProviders => '代理集';

  String get ruleProviders => '规则集';

  String get providerUrlTip => '仅支持远程资源';

  String get ruleSetEmptyTip => '规则集中没有可用的条目';

  String get ruleSetMixedTip => '规则集同时包含域名和 IP 段，无法判断类型';

  String get ruleSetInvalidTip => '无法读取该 mrs 文件';

  String get subscriptionInfo => '订阅信息';

  String get server => '服务器';

  String get ntpInterval => '同步间隔（分钟）';

  String get dialerProxy => '拨号代理';

  String get writeToSystem => '写入系统';

  String get writeToSystemDesc => '写入系统会同时设置系统时钟，Android 上不生效。';

  String get sniffer => '域名嗅探';

  String get overrideDestination => '覆盖目标地址';

  String get forceDnsMapping => '强制DNS映射';

  String get forceDnsMappingDesc => '强制 DNS 映射对通过 DNS 映射得到域名的连接也进行嗅探。';

  String get parsePureIp => '解析纯IP';

  String get forceDomain => '强制嗅探域名';

  String get forceDomainDesc => '强制嗅探域名中的域名同样会被嗅探，其余已有域名的连接不嗅探。';

  String get skipDomain => '跳过域名';

  String get skipSrcAddress => '跳过来源地址';

  String get skipDstAddress => '跳过目标地址';

  String get sniffProtocols => '协议';

  String get ports => '端口';

  String get overrideEntries => '覆写项';

  String get addOverrideEntry => '添加覆写项';

  String get dnsOverrideDesc =>
      '添加的项会覆写所有 URL 和文件配置的 DNS，未添加的项沿用配置自身的设置。自定义配置的 DNS 在其内容中设置。';

  String get settingEntries => '设置项';

  String get addSettingEntry => '添加设置项';

  String get profileSettingsDesc => '仅作用于当前配置，未添加的项使用默认值。';

  String get healthCheck => '健康检查';

  String get discardChanges => '是否放弃更改？';

  String get quickEdit => '快速编辑';

  String get status => '状态';

  String get statusDesc => '关闭 DNS 后将使用系统 DNS。';

  String get respectRules => '遵守规则';

  String get respectRulesDesc =>
      '遵守规则使 DNS 连接遵守规则，需配置 Proxy Server Nameserver。';

  String get dnsMode => 'DNS模式';

  String get fakeipRange => 'Fake-IP范围';

  String get fakeipFilter => 'Fake-IP过滤';

  String get useHosts => '使用Hosts';

  String get useSystemHosts => '使用系统Hosts';

  String get fallbackFilter => 'Fallback过滤';

  String get domain => '域名';

  String get listenRoutingMark => '监听路由标记';

  String get listenRoutingMarkDesc => '监听路由标记仅在 Linux 生效。';

  String get ipv6Timeout => 'IPv6超时（毫秒）';

  String get cacheAlgorithm => '缓存算法';

  String get cacheMaxSize => '缓存大小';

  String get fakeipRange6 => 'Fake-IP范围（IPv6）';

  String get fakeipFilterMode => 'Fake-IP过滤模式';

  String get fakeipTtl => 'Fake-IP TTL';

  String get reset => '重置';

  String get actionView => '显示/隐藏';

  String get actionStart => '启动/停止';

  String get actionMode => '切换模式';

  String get actionProxy => '系统代理';

  String get actionTun => '虚拟网卡';

  String get actionRuleMode => '规则模式';

  String get actionGlobalMode => '全局模式';

  String get actionDirectMode => '直连模式';

  String get actionDelayTest => '测试全部延迟';

  String get actionUpdateProfiles => '更新全部配置';

  String get disclaimer => '免责声明';

  String get disclaimerDesc =>
      '在使用 FlClash（以下简称“本软件”）前，请仔细阅读并充分理解本声明。点击“同意”表示你已阅读并理解以下内容；如不想继续，可点击“退出”。';

  String get disclaimerSoftwareTitle => '软件性质';

  String get disclaimerSoftwareContent =>
      '本软件是基于 Clash.Meta（mihomo）内核的开源网络代理客户端，仅提供配置管理、规则分流与流量转发等本地工具功能。';

  String get disclaimerNoServiceStatement =>
      '本软件自身不提供任何代理服务器、节点、订阅、机场或网络接入服务，也不与任何此类服务的提供者存在合作、代理或担保关系。';

  String get disclaimerUsageTitle => '使用说明';

  String get disclaimerUsageContent =>
      '任何人基于本软件开展的商业活动，包括付费分发、捆绑销售或作为商业服务的组成部分，均与本软件的开发者无关，开发者不为其提供背书、支持或担保。\n\n你须自行遵守所在国家或地区的法律法规，因违法使用本软件产生的后果由你自行承担。';

  String get disclaimerResponsibilityTitle => '用户责任';

  String get disclaimerResponsibilityContent =>
      '你应自行确认使用本软件在你所在国家或地区是合法的，并对使用本软件的全部行为及其后果独立承担法律责任。\n\n你导入的订阅、节点与配置由你自行选择和判断，其来源是否合法、内容是否安全、服务是否稳定，均由你与相关提供者自行负责。';

  String get disclaimerThirdPartyTitle => '第三方内容';

  String get disclaimerThirdPartyContent =>
      '订阅链接、配置文件、规则集、脚本、外部资源及外部链接均由第三方提供，开发者无法也不会对其合法性、准确性、安全性和可用性进行审查或担保。\n\n因使用第三方内容导致的数据泄露、财产损失、账号封禁或其他任何损失，由你与第三方自行解决，开发者不承担任何责任。';

  String get disclaimerWarrantyTitle => '无担保声明';

  String get disclaimerWarrantyContent =>
      '本软件按“现状”和“可用”的原则提供，不附带任何明示或默示的担保，包括但不限于适销性、特定用途适用性、不侵权以及持续可用、无错误、无安全漏洞的担保。\n\n开发者不保证本软件能满足你的需求，也不保证本软件的运行不会中断或不会出现错误。';

  String get disclaimerLiabilityTitle => '责任限制';

  String get disclaimerLiabilityContent =>
      '在适用法律允许的最大范围内，开发者及所有贡献者均不对因使用或无法使用本软件而产生的任何直接、间接、偶然、特殊、惩罚性或后果性损害承担责任，包括但不限于数据丢失、设备损坏、网络异常、业务中断、利润损失或因此引起的任何法律纠纷，即使已被告知发生此类损害的可能性。';

  String get disclaimerPrivacyTitle => '数据收集与隐私';

  String get disclaimerPrivacyContent =>
      '本软件不会收集或上传你的订阅地址、节点信息、配置内容、访问的网站、连接记录、流量内容和日志，这些数据仅保存在你的设备本地，开发者无法获取。\n\n本软件只会在你使用相应功能时访问外部网络，例如更新订阅时访问你提供的订阅地址、检查更新时访问 GitHub。\n\n本软件在所有平台上均未集成任何数据统计或崩溃上报服务。';

  String get disclaimerLicenseTitle => '开源协议';

  String get disclaimerLicenseContent =>
      '本软件以 GPL-3.0 协议开源，你可以依该协议运行、研究、修改和分发本软件；分发本软件或其修改版本时，须同样以 GPL-3.0 协议提供源代码并保留原有的版权声明。\n\n本软件包含的第三方组件（包括 Clash.Meta 内核）分别遵循其各自的开源协议。基于本软件修改或分发的版本所产生的任何问题，与原作者无关。';

  String get disclaimerChangesTitle => '声明变更';

  String get disclaimerChangesContent => '本声明可能随版本更新而修订，以每个版本附带的内容为准。';

  String get disclaimerAcceptTitle => '与开源协议的关系';

  String get disclaimerAcceptContent =>
      '本声明是对软件性质、风险与责任的说明，不是 GPL-3.0 之外的附加条款，也不限制该协议授予你的运行、复制、修改和分发等任何权利；两者不一致时，以 GPL-3.0 为准。';

  String get disclaimerRestateTitle => '复述声明';

  String get disclaimerRestateTip => '为确认你已知悉，请在下方输入框中完整复述以下声明：';

  String get disclaimerRestateHint => '在此输入上述声明';

  String get disclaimerRestateMismatch => '与声明内容不一致';

  String get disclaimerAcknowledgeTitle => '确认声明';

  String get disclaimerAcknowledgeTip => '为确认你已知悉，请阅读以下声明并勾选下方选项：';

  String get disclaimerAcknowledgeLabel => '我已阅读并理解此声明';

  String get agree => '同意';

  String get hotkeyManagement => '快捷键管理';

  String get hotkeyDesc => '全局快捷键在窗口隐藏时依然生效，点击操作即可录制组合键。';

  String get hotkeyNotSet => '未设置';

  String get pressKeyboard => '请按下组合键';

  String hotkeyNeedsModifier(Object modifiers) {
    return '至少包含 $modifiers 中的一个';
  }

  String hotkeyConflictWith(Object action) {
    return '已被“$action”使用，保存后将移到这里';
  }

  String get hotkeyUnavailable => '未能注册，可能已被其他应用占用';

  String get remove => '移除';

  String get noNetwork => '无网络';

  String get exportLogs => '导出日志';

  String get exportSuccess => '导出成功';

  String get iconStyle => '图标样式';

  String get iconStyleFilled => '色块';

  String get iconStylePlain => '纯图标';

  String get iconStyleHidden => '隐藏';

  String get filter => '筛选';

  String get groupBy => '分类';

  String get hideTimeoutProxies => '隐藏超时代理';

  String get stackMode => '栈模式';

  String get network => '网络';

  String get bypassDomain => '排除域名';

  String get pacMode => 'PAC 模式';

  String get pacScript => 'PAC 脚本';

  String get bypassDomainDesc => '排除域名仅在系统代理启用时生效。';

  String get bypassLocalWindowsOnly => '仅 Windows：不带点的内网主机名';

  String get resetTip => '确定要重置吗？';

  String get icon => '图标';

  String get noData => '暂无数据';

  String get fontFamily => '字体';

  String get installedFonts => '已安装字体';

  String get toggle => '切换';

  String get system => '系统';

  String get routeAddress => '路由地址';

  String get interfaceNameMode => '出站网卡';

  String get interfaceNameModeClear => '清空';

  String get interfaceNameModeFollow => '跟随配置';

  String get interfaceNameModeCustom => '自定义';

  String get interfaceName => '网卡名称';

  String get copyEnvVar => '复制环境变量';

  String get memoryInfo => '内存信息';

  String get total => '总计';

  String get releaseMemory => '释放内存';

  String get memoryCoreHeapInuse => '堆内存使用中';

  String get memoryCoreHeapIdle => '堆内存空闲';

  String get memoryCoreStack => '协程栈';

  String get memoryCoreRuntime => '运行时开销';

  String get memoryCoreNotRunning => '内核未运行';

  String get memoryAppResident => '常驻内存';

  String get memoryAppShared => '应用及共享';

  String get memoryEstimateDesc => '基于进程常驻内存估算，可能与系统显示的数值不同。';

  String get memoryEstimateSharedDesc =>
      '内核与应用运行在同一进程，内核部分按运行时统计估算，其余计入应用及共享内存。';

  String get memoryReleased => '内存已释放';

  String memoryReleasedSize(Object size) {
    return '已释放 $size';
  }

  String get releaseMemoryFailed => '释放内存失败';

  String get dialog => '对话框';

  String get cancel => '取消';

  String get fileIsUpdate => '文件有修改，是否保存修改';

  String get profileHasUpdate => '配置文件已经修改，是否关闭自动更新？';

  String get hasCacheChange => '是否缓存修改';

  String get copySuccess => '复制成功';

  String get copyLink => '复制链接';

  String get exportFile => '导出文件';

  String get cacheCorrupt => '缓存已损坏，是否清空？';

  String get detectionTip => '依赖第三方api，仅供参考';

  String get listen => '监听';

  String get undo => '撤销';

  String get redo => '重做';

  String get lineWrap => '自动换行';

  String get none => '无';

  String get advancedConfig => '进阶配置';

  String get addRule => '添加规则';

  String get content => '内容';

  String get ruleTarget => '规则目标';

  String get exitDefault => '默认';

  String get customExit => '自定义出口';

  String get inputExitName => '输入出口名称';

  String get scriptFailed => '脚本运行失败';

  String get sourceIp => '源IP';

  String get noResolve => '不解析IP';

  String get saveChanges => '是否保存更改？';

  String get applyNow => '立即应用';

  String get applied => '已应用';

  String get cannotSave => '无法保存';

  String get navigationBarStyle => '底栏';

  String get floating => '悬浮';

  String get docked => '固定';

  String get slide => '滑动';

  String get fade => '淡入';

  String get pureBlack => '纯黑';

  String get customColor => '自定义颜色';

  String get colorStyle => '配色风格';

  String get grid => '网格';

  String get spectrum => '光谱';

  String get sliders => '滑块';

  String get hue => '色相';

  String get saturation => '饱和度';

  String get brightness => '亮度';

  String get hex => '十六进制';

  String get monochromeScheme => '单色';

  String get vividStyle => '鲜明';

  String get tintedStyle => '氛围';

  String get softStyle => '柔和';

  String get developerMode => '开发者模式';

  String get developerModeEnableTip => '开发者模式已启用。';

  String get messageTest => '消息测试';

  String get messageTestTip => '这是一条消息。';

  String get crashTest => '崩溃测试';

  String get crashDetected => '检测到崩溃';

  String crashDetectedTip(Object name) {
    return '应用连续两次未能完成启动。为打断崩溃循环，已取消选中配置 $name，并跳过本次自动配置，你可以随时重新选中它。';
  }

  String get launchInterrupted => '启动未完成';

  String get launchInterruptedTip => '应用上次在启动过程中意外退出。已跳过本次自动配置，你可以手动启动重试。';

  String get clearData => '清除数据';

  String get textScale => '文本缩放';

  String get textScalePreview => '应用内的文字将以这个大小显示';

  String get followSystem => '跟随系统';

  String get internet => '互联网';

  String get systemApp => '系统应用';

  String get noNetworkApp => '无网络应用';

  String get restoreStrategy => '恢复策略';

  String get restoreStrategyOverride => '覆盖';

  String get restoreStrategyCompatible => '兼容';

  String get logsTest => '日志测试';

  String emptyTip(Object label) {
    return '$label不能为空';
  }

  String urlTip(Object label) {
    return '$label必须为URL';
  }

  String get invalidLinkTip => '不是有效的订阅链接或代理分享链接';

  String numberTip(Object label) {
    return '$label必须为数字';
  }

  String numberRangeTip(Object label, Object min, Object max) {
    return '$label必须在 $min 到 $max 之间';
  }

  String get interval => '间隔';

  String existsTip(Object label) {
    return '$label当前已存在';
  }

  String maxLengthTip(Object label, Object max) {
    return '$label最多$max个字符';
  }

  String get singleImport => '单条导入';

  String get batchImport => '批量导入';

  String get batchUrlInputTip => '每行一个URL';

  String get batchLinkInputTip => '每行一个链接';

  String batchPreviewTip(Object count, Object skipped) {
    return '将添加 $count 项，跳过 $skipped 项已存在';
  }

  String lineIssueTip(Object line, Object message) {
    return '第 $line 行：$message';
  }

  String singleValueTip(Object label) {
    return '$label只能是一项';
  }

  String deleteTip(Object label) {
    return '确定删除当前$label吗？';
  }

  String deleteMultipTip(Object label) {
    return '确定删除选中的$label吗？';
  }

  String nullTip(Object label) {
    return '暂无$label';
  }

  String get script => '脚本';

  String get color => '颜色';

  String get unnamed => '未命名';

  String get pleaseEnterScriptName => '请输入脚本名称';

  String get mixedPort => '混合端口';

  String get socksPort => 'Socks端口';

  String get redirPort => 'Redir端口';

  String get tproxyPort => 'Tproxy端口';

  String portTip(Object label) {
    return '$label 必须在 1024 到 49151 之间';
  }

  String get portConflictTip => '请输入不同的端口';

  String get import => '导入';

  String get importFile => '通过文件导入';

  String get importUrl => '通过URL导入';

  String get startFromScratch => '从零开始';

  String details(Object label) {
    return '$label详情';
  }

  String get creationTime => '创建时间';

  String get process => '进程';

  String get host => '主机';

  String get destination => '目标地址';

  String get destinationGeoIP => '目标地理定位';

  String get destinationIPASN => '目标IP ASN';

  String get specialProxy => '特殊代理';

  String get specialRules => '特殊规则';

  String get remoteDestination => '远程目标';

  String get networkType => '网络类型';

  String get proxyChains => '代理链';

  String get log => '日志';

  String get connection => '连接';

  String get request => '请求';

  String get connected => '已连接';

  String get disconnected => '已断开';

  String get connecting => '连接中…';

  String get restartCoreTip => '您确定要重启核心吗？';

  String get forceRestartCoreTip => '您确定要强制重启核心吗？';

  String get dnsHijacking => 'DNS劫持';

  String get coreStatus => '核心状态';

  String get appendSystemDns => '追加系统DNS';

  String get editRule => '编辑规则';

  String get addedRules => '附加规则';

  String get addedRulesAfterScript => '在脚本之后插入，排在配置规则前面';

  String get controlGlobalAddedRules => '控制全局附加规则';

  String get quickActions => '快捷操作';

  String get rulePresetBlockQuic => '屏蔽 QUIC';

  String get rulePresetBlockStun => '屏蔽 STUN';

  String get rulePresetBlockDot => '屏蔽 DNS over TLS';

  String get rulePresetBlockLoopback => '防止代理回环';

  String get rulePresetSystemServicesDirect => 'Apple 与 Microsoft 直连';

  String get rulePresetBittorrentDirect => 'BT 下载直连';

  String get rulePresetLanDirect => '局域网直连';

  String get extendScript => '扩展脚本';

  String get goToConfigureScript => '前往配置脚本';

  String get goToConfigureAddedRules => '前往配置附加规则';

  String get editGlobalRules => '编辑全局规则';

  String get confirmForceCrashCore => '确定要强制崩溃核心？';

  String get confirmClearAllData => '确定要清除所有数据？';

  String get loading => '加载中…';

  String yearsAgo(num count) {
    return '$count 年前';
  }

  String monthsAgo(num count) {
    return '$count 个月前';
  }

  String daysAgo(num count) {
    return '$count 天前';
  }

  String hoursAgo(num count) {
    return '$count 小时前';
  }

  String minutesAgo(num count) {
    return '$count 分钟前';
  }

  String get justNow => '刚刚';

  String yearsAgoShort(num count) {
    return '$count 年前';
  }

  String monthsAgoShort(num count) {
    return '$count 个月前';
  }

  String daysAgoShort(num count) {
    return '$count 天前';
  }

  String hoursAgoShort(num count) {
    return '$count 小时前';
  }

  String minutesAgoShort(num count) {
    return '$count 分钟前';
  }

  String get noLongerRemind => '不再提示';

  String get turnOn => '开启';

  String get turnOff => '关闭';

  String get vpnConfigChangeDetected => 'VPN 相关配置已改动，点击重启';

  String get restart => '重启';

  String get speedStatistics => '网速统计';

  String get resetPageChangesTip => '当前页面存在更改，确定重置吗？';

  String get customProfile => '自定义';

  String get customResources => '自定义';

  String get unknownNetworkError => '未知网络错误';

  String get backupFromNewerVersion => '该备份来自更高版本的应用，请先更新应用再恢复';

  String get networkTimeoutError => '请求超时，请检查网络或代理后重试';

  String get networkHostLookupError => '无法解析服务器地址，请确认链接正确且 DNS 可用';

  String get monochromeIcon => '单色图标';

  String get networkConnectionError => '无法连接到服务器，请检查网络连接或代理设置';

  String get networkTlsError => '安全连接失败，服务器证书可能无效，或连接被拦截';

  String get networkCancelledError => '请求已取消';

  String networkAccessDeniedError(Object code) {
    return '服务器拒绝访问（HTTP $code），链接可能已过期或凭据有误';
  }

  String networkNotFoundError(Object code) {
    return '该地址下没有内容（HTTP $code），请确认链接是否正确';
  }

  String get networkRateLimitedError => '请求过于频繁（HTTP 429），请稍后再试';

  String networkServerError(Object code) {
    return '服务器出现问题（HTTP $code），请稍后再试';
  }

  String networkBadResponseError(Object code) {
    return '服务器拒绝了请求（HTTP $code）';
  }

  String networkRequestFailed(Object detail) {
    return '网络请求失败：$detail';
  }

  String get invalidBackupFile => '无效备份文件';

  String get pruneCache => '修剪缓存';

  String get backupAndRestore => '备份与恢复';

  String get restore => '恢复';

  String get restoreSuccess => '恢复成功';

  String get restoreOnlyConfig => '仅恢复配置文件';

  String get restoreAllData => '恢复所有数据';

  String get addProfile => '添加配置';

  String get delayTest => '延迟测试';

  String get proxyGroupEmpty => '策略组为空';

  String get confirmExitWindow => '确定要退出当前窗口吗？';

  String get optional => '可选';

  String get maxFailedTimes => '最大失败次数';

  String get testInterval => '测试间隔';

  String get excludeFilter => '排除筛选';

  String get expectedStatus => '预期状态';

  String get strategy => '策略';

  String get tolerance => '容差';

  String get inputProxyGroupName => '输入策略组名称';

  String get helperCorruptTip => 'Helper 服务不可用，无法启用 TUN 模式，请重新安装 FlClash。';

  String get tunAuthorizationFailed => '虚拟网卡授权失败，已关闭。';

  String get sudoPasswordTitle => '输入 sudo 密码';

  String coreBlockedByPolicyTip(Object code) {
    return 'Windows 拒绝运行 FlClashCore.exe（错误 $code）。智能应用控制、AppLocker 等应用控制策略会拦截未签名程序，请在该策略中放行 FlClash 或关闭策略后重试。';
  }

  String get coreBlockedBySmartAppControlTip =>
      'Windows 智能应用控制拦截了未签名的 FlClashCore.exe。请打开 Windows 安全中心 → 应用和浏览器控制 → 智能应用控制设置，选择「关闭」后重新启动 FlClash。智能应用控制关闭后无法再开启，除非重装 Windows。';

  String get hideFromList => '从列表中隐藏';

  String get testWhenUsed => '使用时测试';

  String get disableUDP => '禁用UDP';

  String get confirmDeleteProxyGroup => '确定要删除当前策略组吗？';

  String get ruleEmpty => '规则为空';

  String get inputRuleContent => '输入规则内容';

  String get ruleSet => '规则集';

  String get selectRuleSet => '请选择规则集';

  String get splitStrategy => '分流策略';

  String get selectSplitStrategy => '请选择分流策略';

  String get noResolveHostname => '不解析主机名';

  String get matchSourceIp => '匹配来源IP';

  String get basicInfo => '基础信息';

  String get additionalParameters => '附加参数';

  String get proxyType => '代理类型';

  String get basicStrategy => '基础策略';

  String get editProxy => '编辑代理';

  String get addNodes => '添加节点';

  String get addProxyGroup => '添加策略组';

  String get editProxyGroup => '编辑策略组';

  String get iconUrl => '图标链接';

  String get iconRecords => '图标记录';

  String get custom => '自定义';

  String get ruleActionDomainDesc => '匹配完整域名';

  String get ruleActionDomainSuffixDesc => '匹配域名后缀';

  String get ruleActionDomainKeywordDesc => '匹配域名关键字';

  String get ruleActionDomainRegexDesc => '使用域名正则表达式匹配';

  String get ruleActionDomainWildcardDesc => '通配符匹配，仅支持*和?通配符';

  String get ruleActionGeositeDesc => '匹配 Geosite 内的域名';

  String get ruleActionIpCidrDesc => '匹配 IP 地址范围';

  String get ruleActionIpCidr6Desc => '匹配 IP 地址范围，IP-CIDR6 只是一个别名';

  String get ruleActionIpSuffixDesc => '匹配 IP 后缀范围';

  String get ruleActionIpAsnDesc => '匹配 IP 所属 ASN';

  String get ruleActionGeoipDesc => '匹配 IP 所属国家代码';

  String get ruleActionSrcGeoipDesc => '匹配来源 IP 所属国家代码';

  String get ruleActionSrcIpAsnDesc => '匹配来源 IP 所属 ASN';

  String get ruleActionSrcIpCidrDesc => '匹配来源 IP 地址范围';

  String get ruleActionSrcIpSuffixDesc => '匹配来源 IP 后缀范围';

  String get ruleActionDstPortDesc => '匹配请求目标端口范围';

  String get ruleActionSrcPortDesc => '匹配请求来源端口范围';

  String get ruleActionInPortDesc => '匹配入站端口';

  String get ruleActionInTypeDesc => '匹配入站类型';

  String get ruleActionInUserDesc => '匹配入站用户名，支持使用 / 分隔多个用户名';

  String get ruleActionInNameDesc => '匹配入站名称';

  String get ruleActionRematchNameDesc => '匹配重匹配名称，多个名称用/分隔';

  String get ruleActionProcessPathDesc => '使用完整进程路径匹配';

  String get ruleActionProcessPathRegexDesc => '使用进程路径正则表达式匹配';

  String get ruleActionProcessPathWildcardDesc => '使用进程路径通配符匹配，仅支持*和?通配符';

  String get ruleActionProcessNameDesc => '使用进程匹配，在Android平台可以匹配包名';

  String get ruleActionProcessNameRegexDesc => '使用进程名称正则表达式匹配，在Android平台可以匹配包名';

  String get ruleActionProcessNameWildcardDesc => '使用进程名称通配符匹配，仅支持*和?通配符';

  String get ruleActionUidDesc => '匹配 Linux USER ID';

  String get ruleActionNetworkDesc => '匹配TCP或者UDP';

  String get ruleActionDscpDesc => '匹配DSCP标记（仅限 tproxy udp 入站）';

  String get ruleActionRuleSetDesc => '引用规则集合，需配置rule-providers';

  String get ruleActionAndDesc => '逻辑规则 AND';

  String get ruleActionOrDesc => '逻辑规则 OR';

  String get ruleActionNotDesc => '逻辑规则 NOT';

  String get ruleActionSubRuleDesc => '匹配至子规则，需要注意括号的使用';

  String get ruleActionMatchDesc => '匹配所有请求，无需条件';

  String get contentNotEmpty => '内容不能为空';

  String get splitStrategyNotEmpty => '分流策略不能为空';

  String get timeout => '超时';

  String get delayFailed => '失败';

  String invalidSubRule(Object subRule) {
    return '$subRule 是一个无效的SUB_RULE';
  }

  String invalidPolicy(Object target) {
    return '$target 是一个无效的策略';
  }

  String invalidProxyProvider(Object providerName) {
    return '$providerName 是一个无效的代理集';
  }

  String invalidRuleSet(Object ruleSet) {
    return '$ruleSet 不是有效的规则集';
  }

  String get invalidNetworkContent => '仅支持 tcp 或 udp';

  String get invalidRangeContent => '请输入数字或范围，如 80 或 8000-9000，多个用 / 分隔';

  String get invalidDscpContent => 'DSCP 标记不能超过 63';

  String get invalidCidrContent => '请输入 CIDR 格式的 IP 段，如 192.168.0.0/16';

  String get invalidPortRangeContent => '请输入端口或范围，如 443 或 8000-9000';

  String get invalidHostContent => '请输入域名或 IP 地址';

  String get invalidListenContent => '请输入地址和端口，如 0.0.0.0:1053';

  String invalidProxy(Object proxyName) {
    return '$proxyName 是一个无效的代理';
  }

  String get locationPermissionRequired => '需要位置权限';

  String locationPermissionGuide(Object appName) {
    return '1. 打开 系统设置 > 隐私与安全性\n2. 选择 定位服务\n3. 在右侧列表中找到并勾选 $appName\n\n完成设置后，返回应用即可正常使用。感谢您的配合。';
  }

  String get prerequisites => '前置条件';

  String get ignoreBatteryOptimization => '忽略电池优化';

  String get locationPermission => '位置权限';

  String get locationPermissionDesc =>
      '根据系统要求，获取Wi-Fi名称需要您授予位置权限。Android 上请选择“始终允许”，否则应用在后台时无法获取 Wi-Fi 名称。';

  String get excludeSsids => '排除SSIDs';

  String get excludeSsidsDesc => '连接到被排除 SSID 的 Wi-Fi 时，将会自动切换应用运行状态。';

  String get ssidsEmpty => 'SSIDs为空';

  String get onDemand => '按需运行';

  String get locationPermissionDeniedMessage =>
      '位置权限已被拒绝，无法获取当前 Wi-Fi 名称。请前往系统设置手动开启位置权限。';

  String get addSsid => '添加SSID';

  String get editSsid => '编辑SSID';

  String get authorized => '已授权';

  String get tapToAuthorize => '点击授权';

  String get suspended => '挂起中…';

  String get resourceUpdateInterval => '自动更新间隔';

  String get resourceUpdateIntervalTip => '自动更新间隔必须大于0';

  String get hours => '小时';

  String get minutes => '分钟';

  String get geoResources => 'Geo';

  String geoSkipped(Object name) {
    return '$name 已是最新版本';
  }

  String geoUpdated(Object name) {
    return '$name 已更新';
  }

  String secondsCount(num count) {
    return '$count 秒';
  }

  String proxiesCount(num count, Object label) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$label 个代理',
    );
    return '$_temp0';
  }

  String rulesCount(num count, Object label) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$label 条规则',
    );
    return '$_temp0';
  }

  String proxyGroupsCount(num count, Object label) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$label 个策略组',
    );
    return '$_temp0';
  }

  String get changelogBreaking => '重大变更';

  String get changelogFeatures => '新功能';

  String get changelogFixes => '问题修复';

  String get changelogPerformance => '性能优化';

  String get changelogReverts => '已回滚';

  String get close => '关闭';

  String get back => '返回';

  String get minimize => '最小化';

  String get maximize => '最大化';

  String get unmaximize => '向下还原';

  String get pinWindow => '窗口置顶';

  String get unpinWindow => '取消置顶';

  String get exitFullScreen => '退出全屏';

  String get torch => '手电筒';

  String get pickFromAlbum => '从相册选择';

  String get closeConnections => '关闭连接';

  String get scrollToSelected => '滚动到已选';

  String get showMore => '展开';

  String get showLess => '收起';

  String get previousMatch => '上一个匹配';

  String get nextMatch => '下一个匹配';

  String get clearSearch => '清除搜索';

  String get noSearchResults => '没有匹配的结果';

  String get showPassword => '显示密码';

  String get hidePassword => '隐藏密码';

  String get authorize => '授权';

  String get installedAppsPermissionRequired => '需要读取应用列表权限';

  String get installedAppsPermissionDesc =>
      '当前系统在授权前不会提供已安装的应用列表，授权后即可配置分应用代理。';

  String get installedAppsPermissionDeniedMessage =>
      '读取应用列表权限已被拒绝，无法获取已安装的应用。请前往系统设置手动开启。';

  String get outboundIp => '出站 IP';

  String get ipAddress => 'IP 地址';

  String get ipQualityLevel => '等级';

  String get ipQualityGood => '优';

  String get ipQualityNormal => '普通';

  String get ipQualityRisky => '风险';

  String get ipType => '类型';

  String get ipTypeResidential => '住宅';

  String get ipTypeMobile => '移动网络';

  String get ipTypeBusiness => '商业';

  String get ipTypeHosting => '机房';

  String get ipFlags => '命中标记';

  String get ipFlagProxy => '代理';

  String get ipFlagVpn => 'VPN';

  String get ipFlagTor => 'Tor';

  String get ipFlagAbuser => '滥用记录';

  String get ipOrganization => '组织';

  String get ipAsn => 'ASN';

  String get ipQualitySource => '采用来源';

  String get ipQualitySources => '各来源';

  String get ipQualityFailed => '类型查询失败';

  String get ipQualityRetry => '重新查询';

  String get ipSourceNoType => '无法判定类型';

  String get ipSourceRateLimited => '限流';

  String get ipSourceIpMismatch => '出站 IP 不一致';

  String get hideIp => '隐藏 IP';

  String get editorUnavailable => '编辑器不可用';

  String get replace => '替换';

  String get replaceAll => '全部替换';

  String get cameraPermissionRequired => '需要相机权限';

  String get cameraPermissionDesc => '请在系统设置中允许访问相机以扫描二维码，或从相册选择二维码图片。';

  String get cameraUnavailable => '相机不可用';

  String get retry => '重试';

  String get invalidProfileQrcode => '该二维码不包含配置文件链接';

  String get dnsQueries => 'DNS查询';

  String get recordType => '记录类型';

  String get answers => '应答';

  String get responseCode => '响应码';

  String get error => '错误';

  String get initiator => '发起方';

  String get cache => '缓存';

  String get yes => '是';

  String get no => '否';

  String get nonTextProviderFile => '该外部资源不是文本文件';

  String get addCustomProxy => '添加代理';

  String get definitionNotMap => '配置必须是包含 name 和 type 的 YAML 映射';

  String get ruleTextInvalid => '规则必须以受支持的类型开头，例如 DOMAIN,example.com,DIRECT';

  String get ruleListInvalid =>
      '规则必须是 YAML 列表，每项一条规则，例如 - DOMAIN,example.com,DIRECT';

  String get shareLinksInvalid => '无法从链接中读取代理';

  String shareLinkUnreadable(Object link) {
    return '无法从 $link 中读取代理';
  }

  String proxiesProfileLabel(Object name, Object count) {
    return '$name 等 $count 个代理';
  }

  String get singleShareLinkOnly => '这里只能填写一条链接，多条请在列表的快速编辑中填写';

  String get username => '用户名';

  String get emptyFallback => '空组兜底';

  String get defaultSelected => '默认选中';

  String get hashByInUser => '按入站用户哈希';

  String get appProxiesEmpty => '暂无本地代理';

  String get nodes => '节点';

  String get localProxies => '本地代理';

  String get customIssueEmptyName => '名称为空';

  String customIssueReservedName(Object name) {
    return '$name 是内置策略名，不能在此使用';
  }

  String customIssueDuplicateName(Object name) {
    return '名称 $name 已被其他代理或策略组使用';
  }

  String customIssueCoreRejected(Object message) {
    return '内核无法解析该代理：$message';
  }

  String customIssueMissingProxies(Object names) {
    return '以下代理或策略不存在：$names';
  }

  String customIssueMissingProviders(Object names) {
    return '以下代理集不存在：$names';
  }

  String get customIssueNoProxySource => '未选择任何代理或代理集，内核会拒绝该策略组';

  String customIssueGroupLoop(Object path) {
    return '策略组之间存在循环引用：$path';
  }

  String customIssueInvalidEmptyFallback(Object name) {
    return '空组兜底只能是代理，$name 不存在或是策略组';
  }

  String customIssueInvalidFilter(Object name, Object message) {
    return '$name不是有效的正则：$message';
  }

  String customIssueMissingDialer(Object name) {
    return '拨号代理 $name 不存在';
  }

  String customIssueDialerLoop(Object proxy, Object target) {
    return '$proxy 经 $target 拨号，而 $target 又会回到 $proxy，形成环路';
  }

  String dialerProxyLoopStopped(Object name) {
    return '经 $name 拨号会绕回使用它的代理，连接已中止';
  }

  String customIssuesSummary(Object count) {
    return '$count 项存在问题，应用配置可能失败';
  }

  String providerInUse(Object label, Object profiles) {
    return '$label 仍被 $profiles 使用，删除后这些配置会异常。确定删除吗？';
  }

  String proxyGroupInUse(Object label) {
    return '$label 仍被当前配置的规则、策略组、拨号代理、DNS 或 NTP 引用，删除后这些引用会失效。确定删除吗？';
  }

  String proxiesRemovedTip(Object removed) {
    return '以下代理将被删除：$removed。改了名字的行按新代理处理，自定义配置中对被删除代理的引用会标为缺失。确定应用吗？';
  }

  String proxiesReplacedTip(Object removed, Object added) {
    return '以下代理将被删除：$removed。以下代理将新增：$added。改了名字的行按新代理处理，自定义配置中对被删除代理的引用会标为缺失。确定应用吗？';
  }

  String get fontSize => '大小';

  String get large => '大';

  String get extraLarge => '超大';

  String get switchProfile => '切换配置';

  String get lastUpdated => '上次更新';

  String get filters => '筛选';

  String get label => '标签';

  String get regex => '正则';

  String get matchCase => '区分大小写';

  String get iconSets => '图标集';

  String get invalidIconSet => '不是有效的图标集';

  String get recommendedIcons => '推荐';

  String get localImage => '本地图片';

  String get iconSetsEmptyTip => '暂无图标集，可在「自定义配置资源 → 图标集」中添加';

  String get outbound => '出站';

  String get strictRoute => '严格路由';

  String get congestionController => 'TCP 拥塞控制';

  String get congestionControllerDesc => 'TCP 拥塞控制仅在 mips 栈生效。';

  String get routeExcludeAddress => '排除路由地址';

  String get keepAliveIdle => 'TCP 保持活动空闲时间';

  String get disableKeepAlive => '禁用 TCP 保持活动';

  String get routingMark => '路由标记';

  String get strictRouteDesc => '严格路由防止 DNS 等流量绕过虚拟网卡，关闭 IPv6 时会阻断本机的 IPv6 连接。';

  String get initFailed => '启动失败';

  String get initFailedTip =>
      'FlClash 启动时出错，无法继续运行。可以复制错误详情用于反馈；如果问题反复出现，清除数据后通常可以重新启动。';

  String get errorDetails => '错误详情';

  String get stackTrace => '堆栈信息';

  String get clearDataAndExitTip => '将删除所有配置、设置和本地数据，随后关闭应用。重新打开即可从头开始。';

  String clearDataFailed(Object detail) {
    return '清除数据失败：$detail';
  }

  String get bypassPrivateRoute => '绕过私有路由地址';

  String get disableIcmpForwarding => '禁用ICMP转发';

  String get disableIcmpForwardingDesc =>
      '禁用 ICMP 转发后由虚拟网卡直接应答 ping，ping 将不再显示真实延迟。';

  String get excludeInterface => '排除网卡';

  String get includeInterface => '包含网卡';

  String get includeInterfaceDesc => '只有从包含网卡进入的流量经过虚拟网卡，设置后排除网卡不再生效。';

  String get includeUid => '包含用户 ID';

  String get excludeUid => '排除用户 ID';

  String get excludeSrcPort => '排除源端口';

  String get excludeDstPort => '排除目标端口';

  String get udpTimeout => 'UDP 超时';

  String get udpTimeoutDesc => 'UDP 超时以秒为单位，仅在 gvisor、system 和 mixed 栈生效。';

  String get dnsHijackDesc => '未添加时劫持所有发往 53 端口的 DNS 请求（any:53）。';

  String get tunOverrideDesc =>
      '添加的项会覆写所有配置的虚拟网卡设置，未添加的项沿用配置自身的设置。自定义配置自己添加的项优先。';

  String get generalOverrideDesc =>
      '添加的项会覆写所有配置的对应设置，未添加的项沿用配置自身的设置，配置未设置时使用内核默认值。';

  String get profileTunSettingsDesc => '仅作用于当前配置，并优先于网络设置中的虚拟网卡覆写项。';

  String settingsCount(num count) {
    return '$count 项设置';
  }

  String sectionsInEffect(Object count) {
    return '$count 项生效';
  }

  String itemsCount(num count) {
    return '$count 项';
  }

  String get additionalPrefix => '名称前缀';

  String get additionalSuffix => '名称后缀';

  String get skipCertVerify => '跳过证书验证';

  String get ipVersion => 'IP 版本';

  String get addFilters => '添加筛选';

  String failedItem(Object label, Object message) {
    return '$label：$message';
  }

  String failedCount(Object count) {
    return '$count 项失败，点击查看';
  }

  String get importConfigInvalid => '此文件不是可导入的配置';

  String get importConfigReplaceTip => '导入会替换此配置现有的策略组、规则和设置';

  String get networkName => '网络名称';

  String get networkSecret => '网络密码';

  String get peers => '初始节点';

  String get virtualIpv4 => '虚拟 IPv4';

  String get hostname => '主机名';

  String get exitNodes => '出口节点';

  String get cipher => '加密方式';

  String get protocol => '协议';

  String get protocolParam => '协议参数';

  String get obfs => '混淆';

  String get obfsParam => '混淆参数';

  String get obfsPassword => '混淆密码';

  String get obfsMode => '混淆模式';

  String get obfsHost => '混淆主机';

  String get plugin => '插件';

  String get pluginMode => '插件模式';

  String get pluginHost => '插件主机';

  String get pluginPath => '插件路径';

  String get pluginUsername => '插件用户名';

  String get pluginPassword => '插件密码';

  String get pluginCipher => '插件加密方式';

  String get privateKey => '私钥';

  String get publicKey => '公钥';

  String get privateKeyPassphrase => '私钥密码';

  String get preSharedKey => '预共享密钥';

  String get secretKey => '密钥';

  String get transport => '传输协议';

  String get uploadBandwidth => '上行带宽';

  String get downloadBandwidth => '下行带宽';

  String get protocolVersion => '协议版本';

  String get portHopping => '端口跳跃';

  String get hopInterval => '跳跃间隔';

  String get congestionControl => '拥塞控制';

  String get udpRelayMode => 'UDP 中继模式';

  String get allowedIps => '允许的 IP';

  String get remoteDnsResolve => '远程 DNS 解析';

  String get clientFingerprint => '客户端指纹';

  String get requestHeaders => '请求头';

  String transportHeaders(Object transport) {
    return '$transport 请求头';
  }

  String get required => '必填';

  String get ageSecretKey => 'age 私钥';

  String get hoverText => '悬浮文字';

  String get ageEncryptedProfile => '配置已加密';

  String get ageSecretKeyRequiredTip => '该配置已用 age 加密，需要 age 私钥才能解密';

  String get currentOutboundDesc => '含启动键，不可移除';

  String get running => '运行中';

  String get root => 'Root';

  String get notRunning => '未运行';

  String trafficPeak(Object value) {
    return '峰值 $value';
  }

  String trafficTotal(Object value) {
    return '累计 $value';
  }

  String get ipQualityShort => '质量';

  String get ipTypeUnknown => '类型未知';

  String get tapIconToRetry => '点击图标重试';

  String get networkTakeover => '网络接管';

  String portValue(Object port) {
    return '端口 $port';
  }

  String serviceAbnormalCount(num count) {
    return '$count 项异常';
  }

  String get serviceAllAvailable => '全部可用';

  String get serviceShownOnDashboard => '显示在仪表盘';

  String groupTimeoutCount(Object count) {
    return '$count 超时';
  }

  String get groupCountUnit => '个';

  String groupCount(num count) {
    return '$count 个';
  }

  String get proxyGroupsAfterStart => '启动后在这里显示策略组';

  String get usedShort => '已用';

  String profileUpdatedAt(Object time) {
    return '更新于 $time';
  }

  String profileExpiresIn(Object date, num days) {
    return '$date 到期，剩余 $days 天';
  }

  String profileDaysLeft(num days) {
    return '剩余 $days 天';
  }

  String get target => '目标';

  String get outboundExit => '出口';

  String get duration => '时长';

  String get traffic => '流量';

  String get totalDownload => '下载总量';

  String get totalUpload => '上传总量';

  String get initiatorShort => '发起';

  String get result => '结果';

  String get elapsed => '耗时';

  String get connectionStats => '连接统计';

  String get connectionStatsDesc => '实时连接、最近请求、DNS查询';

  String get memoryInfoDesc => '应用与内核占用的内存';

  String get editDashboard => '编辑仪表盘';

  String get done => '完成';

  String get dashboardAddableSection => '可添加';

  String customImportDroppedSubRules(num count, Object label) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '自定义配置不支持子规则，已丢弃 $label 条 SUB-RULE 规则',
    );
    return '$_temp0';
  }

  String get autoInclude => '自动包含';

  String get allReferencedProxies => '全部被引用的代理';

  String get allReferencedProxyProviders => '全部被引用的代理集';

  String get clearDnsCache => '清除DNS缓存';

  String get dnsCacheCleared => 'DNS缓存已清除';

  String get clearDnsCacheFailed => '清除DNS缓存失败';

  String get select => '选中';

  String get preferred => '首选';

  String get addToLocalProxies => '添加到本地代理';

  String addedToLocalProxies(Object name) {
    return '已将 $name 添加到本地代理';
  }

  String alreadyInLocalProxies(Object name) {
    return '本地代理中已有 $name';
  }

  String get mitm => 'MITM';

  String get httpsDecryption => 'HTTPS 解密';

  String get httpCapture => '抓包';

  String get httpCaptureDesc => '记录“主机名”中列出的主机的请求，在连接详情中查看。记录只保存在内存中。';

  String get httpCaptureNoHosts =>
      '未列出任何主机，不会记录内容。请在 MITM 页的“主机名”中添加，或在连接详情中加入。';

  String get httpCaptureLimit => '最多记录条数';

  String httpCaptureLimitDesc(Object memory, Object body) {
    return '达到此条数或占满 $memory 内存后，先丢弃最早的记录。每段内容只保留前 $body。';
  }

  String get httpRequests => 'HTTP 请求';

  String get httpRequestsMissing => '抓包开启前发出或已被清除的请求不在列表中。';

  String get httpRequestCleared => '这条请求的记录已清除';

  String get httpCaptureOff => '抓包未开启';

  String get inProgress => '进行中';

  String get method => '方法';

  String get originalUrl => '原 URL';

  String get timeToFirstByte => '首字节耗时';

  String get requestBody => '请求体';

  String get response => '响应';

  String get responseBody => '响应体';

  String get responseHeaders => '响应头';

  String get matchedRules => '命中的规则';

  String get overview => '概览';

  String get viewAll => '查看全部';

  String get copyAsBase64 => '复制为 Base64';

  String get copyAsCurl => '复制为 cURL';

  String get closeConnection => '关闭连接';

  String get copyHost => '复制主机';

  String get copyDestination => '复制目标地址';

  String get copyRequest => '复制请求';

  String get copyResponse => '复制响应';

  String get copyResponseBody => '复制响应体';

  String get httpBodyProtobufGuess => '按 Protobuf 解析，没有 .proto：只有字段编号，类型是推测的。';

  String get exportHar => '导出 HAR';

  String get mitmAddRejectRule => '添加拒绝规则';

  String get mitmAddMapLocalRule => '添加本地映射规则';

  String get httpExportPrivateTitle => '包含隐私信息';

  String get httpExportPrivate => '请求里可能有 Cookie、令牌、密码和表单内容，分享前请确认内容和对象。';

  String get mitmRuleCopiedForStash => '这个模块是 Stash 覆写，规则已复制，请手动添加。';

  String get binaryData => '二进制数据';

  String get httpBodyNotKept => '内存紧张时未记录这段内容。';

  String get httpBodyTruncated => '只记录了这段内容的开头部分。';

  String httpBodyUndecoded(Object encoding) {
    return '无法解码 $encoding，显示的是传输时的原始数据。';
  }

  String get mitmEnableTip =>
      '开启后，FlClash 能读取发往被解密主机的全部内容，包括 Cookie 和密码。请只为需要改写的主机开启。';

  String get generateCertificate => '生成证书';

  String get regenerateCertificate => '重新生成证书';

  String get regenerateCertificateTip =>
      '新证书会替换当前证书，FlClash 会尽量把当前证书从本机信任的根证书中移除。信任当前证书的其他设备都需要安装新证书。';

  String get exportCertificate => '导出证书';

  String get installCertificate => '安装到系统';

  String get installCertificateSuccess => '证书已安装';

  String validUntil(Object date) {
    return '有效期至 $date';
  }

  String get mitmCertificateExportTip => '导出后在要解密的设备上信任此证书。';

  String get mitmTrustReady => '已信任';

  String get mitmTrustUntrusted => '未完全信任';

  String get mitmTrustNotInstalled => '未安装';

  String get mitmTrustChecking => '正在检查…';

  String get mitmCertificateAndroidReadyTip => '只有信任用户证书的应用（多为浏览器）会被解密。';

  String get mitmAndroidRootDesc =>
      '未 root 时只能解密信任用户证书的应用，多为浏览器；root 后可解密所有应用。';

  String get mitmCertificateLinuxTip => 'Flatpak 版浏览器需要手动导入导出的证书。';

  String mitmCertutilMissing(Object command) {
    return 'Chrome 和 Firefox 使用自己的证书库，需要 certutil：$command';
  }

  String mitmMissingStores(Object stores) {
    return '尚未加入：$stores';
  }

  String get httpRequestsReadFailed => '无法读取请求';

  String get requestBodyReadFailed => '无法读取请求体';

  String get responseBodyReadFailed => '无法读取响应体';

  String mitmGrpcOverLimit(Object size) {
    return '解压后超过 $size MB，显示压缩数据';
  }

  String mitmUntrustedStores(Object stores) {
    return '已安装但未信任：$stores';
  }

  String get mitmSystemStoreFailed => '无法把证书加入系统信任的根证书';

  String get mitmRootUntilReboot =>
      '未找到可保留证书的 Magisk、KernelSU 或 APatch，重启手机后需要重新安装。';

  String get mitmRootPendingReboot => '证书将在重启手机后生效。';

  String get mitmInstallSystemCaTip =>
      '检测到 root，证书将以 Magisk、KernelSU 或 APatch 模块“FlClash MITM CA”加入系统信任的根证书。之后本机所有应用都会信任它，持有其私钥的人可以解密本机的 HTTPS 流量。如需撤销，可重新生成证书，或在 root 管理器中移除该模块并重启。若拒绝 root 授权，将改为安装用户证书。';

  String get mitmInstallUserCaTip =>
      '未检测到 root，证书只能安装为用户证书。只有信任用户证书的应用（多为浏览器）会被解密，其他应用访问列出的主机会失败，请不要列出它们的主机。Android 11 起需在系统设置中手动完成安装。';

  String mitmCertificateSavedTip(Object fileName) {
    return '已将 $fileName 保存到“下载”。请在系统设置的“安全 › 加密与凭据 › 安装证书 › CA 证书”中安装。';
  }

  String get openSettings => '打开设置';

  String mitmRemoveOldCertificateTip(Object name) {
    return '请在系统设置的“安全 › 加密与凭据 › 信任的凭据 › 用户”中移除旧证书 $name，再安装新证书。';
  }

  String mitmOldCertificateLeftTip(Object name) {
    return '无法移除旧证书 $name，请自行从信任的根证书中移除。';
  }

  String mitmOldSystemCertificateLeftTip(Object name) {
    return '旧证书 $name 仍在系统信任的证书中。请在 root 管理器中允许 FlClash 使用 root 后重新生成，或在其中移除“FlClash MITM CA”模块并重启。';
  }

  String get removeCertificate => '移除证书';

  String get removeCertificateSuccess => '已移除证书';

  String get mitmSystemStoreRemoveFailed => '无法把证书从系统信任的根证书中移除';

  String get mitmRemoveInSettings => '在系统设置中移除';

  String mitmRemoveUserCertificateTip(Object name) {
    return 'Android 不允许应用移除用户证书。请在“安全 › 加密与凭据 › 信任的凭据 › 用户”中移除 $name。';
  }

  String get mitmCannotRemove => '无法移除';

  String get mitmRemoveSystemCertificateTip =>
      '证书由 root 模块“FlClash MITM CA”加入系统。请在 root 管理器中允许 FlClash 使用 root 后再试，或在其中移除该模块并重启手机。';

  String get mitmDecryptHost => '解密此主机';

  String mitmDecryptHostTip(Object host) {
    return '要把 $host 加入主机名列表吗？之后 FlClash 能读取发往它的内容，包括 Cookie 和密码。';
  }

  String get mitmClientRefusedCertificate => '客户端拒绝了证书。请安装证书；如果应用固定了证书，请排除此主机。';

  String get mitmExcludeHost => '排除解密';

  String mitmExcludeHostTip(Object host) {
    return '要把 -$host 加到主机名列表顶部吗？之后不再解密该主机。';
  }

  String get urlRewrite => 'URL 重写';

  String get headerRewrite => 'Header 重写';

  String get bodyRewrite => 'Body 重写';

  String get mapLocal => '本地映射';

  String get requestBodyMock => '请求体替换';

  String get clientSourceAddress => '客户端地址';

  String get skipVerifyHostname => '不校验证书的主机';

  String get mitmModules => '模块';

  String get mitmModule => '模块';

  String get mitmModuleInvalid =>
      '这不是 Surge 模块、Loon 插件、Quantumult X 片段或 Stash 覆写';

  String get arguments => '参数';

  String get mitmRoutingRules => '分流规则';

  String get mitmIgnoredLines => '忽略的行';

  String get mitmModuleRulesDesc => '分流规则排在配置自身的规则之前。';

  String get mitmRequestRulesDesc =>
      '模块里的 URL-REGEX 和 USER-AGENT 规则已改成 URL 重写，逐个请求判断：明文 HTTP 请求都会判断，HTTPS 只在 MITM 主机名里的连接上判断。';

  String mitmModuleSystemTip(Object system) {
    return '为 $system 编写，部分行可能不适用于本设备。';
  }

  String mitmModuleRequirementTip(Object requirement) {
    return '模块要求 $requirement，本设备不满足，可能无法按预期工作。';
  }

  String mitmExitModules(Object modules) {
    return '来自模块：$modules';
  }

  String get mitmModuleRiskTitle => '启用此模块？';

  String get mitmNetworkRisk =>
      '生成配置时，它会修改下列网络设置，并优先于你在 FlClash 中对同一项的设置。关闭或删除模块后即恢复。';

  String mitmSkipVerifyRisk(Object hosts) {
    return '开启后，将不再校验下列主机的服务器证书，冒充这些服务器的连接不会被发现：$hosts';
  }

  String mitmClientSourceRisk(Object addresses) {
    return '它只为这些客户端解密：$addresses。开启 TUN 时，本机应用经 TUN 地址连入 FlClash，可能因此不再解密。';
  }

  String get mitmClientSourceTunTip =>
      '开启 TUN 时，本机应用的来源是 TUN 地址；列表不包含它时，本机应用的流量不会被解密。';

  String get mitmNetworkChanges => '网络设置';

  String mitmChangeReplace(Object values) {
    return '替换为 $values';
  }

  String mitmChangeInsert(Object values) {
    return '在前面添加 $values';
  }

  String mitmChangeAppend(Object values) {
    return '添加 $values';
  }

  String get mitmChangeOverridesYours => '会盖过你的设置';

  String mitmChangeReplacedBy(Object module) {
    return '已被模块 $module 覆盖';
  }

  String mitmSkipSection(Object section) {
    return '不支持 [$section] 段';
  }

  String get mitmSkipSetting => '不支持此设置';

  String get mitmSkipScriptType => '不支持此类脚本';

  String get mitmSkipRule => '不支持此规则类型';

  String get mitmSkipHttpRulePolicy =>
      'URL-REGEX 和 USER-AGENT 规则只能用 REJECT 类策略';

  String get mitmSkipFinalRule => '模块的规则排在最前面，兜底规则会盖住后面的所有规则';

  String get mitmSkipDeviceRule => '这类规则依赖 FlClash 读不到的设备或网络信息';

  String get mitmSkipRequirement => '这一行的使用条件在本设备上不满足';

  String get mitmSkipManagedCa => 'CA 证书由 FlClash 管理，模块不能更改';

  String get mitmSkipProxies => '模块不能修改节点和策略组';

  String get mitmSkipAppOnly => '这是原 App 独有的功能，FlClash 没有对应项';

  String get mitmSkipReflect => 'FlClash 不能把数据包原路弹回';

  String get mitmSkipConditional => '不支持条件重写';

  String get mitmSkipSkipVerifyAll => '不会对全部主机关闭证书校验';

  String get mitmSkipRelativeData => '此行引用的文件不是附件，请改用 URL 或添加为附件';

  String get mitmSkipNotDownloaded => '其文件尚未下载';

  String get mitmSkipUnreadable => '无法识别此行';

  String get mitmAddLocalFile => '添加本地文件';

  String get mitmNewModule => '新建模块';

  String get mitmAttachments => '附件';

  String get mitmAttachmentsDesc => '行内按文件名引用附件，如 script-path=a.js。';

  String mitmFileTooLarge(Object size) {
    return '文件大于 $size MB';
  }

  String get mitmSkipDisabled => '已被参数关闭';

  String get mitmSkipEvent => '不支持此事件';

  String get mitmRunScript => '立即运行';

  String get mitmScriptCron => '定时';

  String get mitmScriptEvent => '事件';

  String get mitmScriptGeneric => '通用';

  String get mitmExcluded => '排除';

  String get mitmScriptNoOutput => '脚本已运行完毕，没有输出';

  String get mitmScriptRiskTitle => '运行此模块的脚本？';

  String get mitmModulesTurnedOff => '模块已关闭';

  String mitmModuleTurnedOffDesc(Object name) {
    return '$name 的更新带来了你未同意过的脚本或网络改动';
  }

  String mitmModulesTurnedOffDesc(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个模块的更新带来了你未同意过的脚本或网络改动',
    );
    return '$_temp0';
  }

  String get mitmScriptRisk =>
      '它的脚本能读取并修改所匹配主机的流量，包括 Cookie 和令牌，还能自行发送请求。只在信任其来源时开启。开启后，它之后的更新会直接生效。';

  String get mitmModuleUnreadableRisk => '无法读取模块文件，不清楚它会改动什么。只在信任其来源时开启。';

  String get skipServerCertVerify => '跳过服务器证书验证';

  String get blockQuic => '阻止 QUIC';

  String get http2 => 'HTTP/2';

  String get decryptUntrusted => '本机未信任时也解密';

  String invalidOfCount(Object invalid, Object total) {
    return '$total 条中 $invalid 条无效';
  }

  String get batchLineInputTip => '每行一项';

  String get downloadingUpdate => '正在下载更新';

  String get updateFailed => '更新失败';

  String get updateDownloadTest => '更新下载测试';

  String get liveStatusTest => '实时状态卡片测试';

  String get updateDownloadStarted => '已开始下载更新，可在首页查看进度';

  String get updateReady => '更新已就绪';

  String get updateReadyTip => '更新已下载，点击安装';

  String get stopUpdateDownloadTip => '要停止下载更新吗？';

  String get forceRestartCoreAsk => '强制重启核心？';

  String get forceRestartCoreAskDesc => '进行中的连接会断开';

  String get stopUpdateDownloadDesc => '已下载的部分会被删除';

  String get stopDownload => '停止';

  String get updateInstallFailed => '无法安装更新，可以前往发布页手动下载。';

  String get updateNotVerified => '下载的更新未通过校验。';

  String get updateRestartTip => 'FlClash 将关闭以安装更新，完成后自动重新打开。';

  String get updateDownloadFailed => '无法下载更新。';

  String get updateFileMissing => '未找到更新文件，请在发布页手动下载。';

  String get defaultNameserverDesc => '用于解析其他 DNS 服务器的域名，只能填写 IP 地址。';

  String get nameserverDesc =>
      '默认使用的 DNS 服务器，如 223.5.5.5、tls://1.1.1.1、https://dns.google/dns-query。';

  String get fallbackDesc => 'Nameserver 的结果被 Fallback 过滤判定为污染时，改用这些服务器的结果。';

  String get proxyServerNameserverDesc => '仅用于解析代理服务器的域名。';

  String get proxyServerNameserverPolicyDesc =>
      '匹配的代理服务器域名改用此处指定的 DNS 服务器，优先于 Proxy Server Nameserver。';

  String get directNameserverDesc => '用于解析直连连接的域名。';

  String get nameserverPolicyDesc =>
      '匹配的域名改用此处指定的 DNS 服务器，优先于 Nameserver 和 Fallback。';

  String get fakeipFilterDesc =>
      '这些域名不使用 Fake-IP，返回真实 IP；过滤模式为 whitelist 时则只有它们使用 Fake-IP。';

  String get fallbackFilterGeositeDesc => '属于这些 GeoSite 分类的域名直接使用 Fallback 解析。';

  String get fallbackFilterIpcidrDesc =>
      'Nameserver 返回这些网段内的 IP 时，改用 Fallback 的结果。';

  String get fallbackFilterDomainDesc => '这些域名直接使用 Fallback 解析。';

  String get liveStatus => '实时状态';

  String get coreStopped => '核心已停止';

  String get coreStoppedDesc => '应用与核心的连接已断开';

  String coreStoppedWithReason(Object reason) {
    return '应用与核心的连接已断开：$reason';
  }

  String mixedPortReset(Object value, Object port) {
    return '混合端口不能是 $value，已恢复为 $port';
  }

  String get restartCore => '重启核心';

  String get installUpdate => '安装更新';

  String liveStatusPosition(Object index, Object count) {
    return '第 $index 项，共 $count 项';
  }

  String get coreStarting => '正在启动核心';

  String get coreStartingDesc => '正在连接核心';

  String get coreRunning => '核心运行中';

  String get coreRunningDesc => '应用已连接到核心';

  String get forceRestartCore => '强制重启';

  String get vpnPermissionNotGranted =>
      '未获得 VPN 权限，VPN 没有启动。其他应用设为始终开启的 VPN 时也会如此。';

  String get vpnServiceStartFailed => 'VPN 服务无法启动。';

  String get activateProfile => '启用此配置';

  String get activateProfileWithProxy => '启用此配置并切换节点';

  String get aiAvailable => '可用';

  String get aiBatchProbeTooltip => '批量检测 AI 网关可用性与延迟';

  String get aiBatchProbeAntigravityTooltip => '批量检测 Antigravity 网关可用性与延迟';

  String get aiBatchProbeGeminiTooltip => '批量检测 Gemini 网关可用性与延迟';

  String get aiBatchProbeOpenAiTooltip => '批量检测 OpenAI 网关可用性与延迟';

  String get aiCachedPurityTooltip => '已缓存的 IP 纯净度摘要（点击卡片查看详情）';

  String get aiCompactBadgeHint => '点击卡片查看 AI 网关与 IP 纯净度详情';

  String get aiGatewayAntigravity => 'Antigravity';

  String get aiGatewayCodex => 'ChatGPT/Codex';

  String get aiGatewayGemini => 'Gemini';

  String get aiGatewaySection => 'AI 网关实测';

  String get aiIpPurityCollapse => '收起明细';

  String get aiIpPurityExpand => '展开明细';

  String get aiIpPurityLoading => '正在查询 IP 纯净度...';

  String get aiIpPuritySection => 'IP 纯净度';

  String get aiIpPuritySectionTooltip => '按需查询节点出口 IP 归属、风控与 Google 纯净度';

  String get aiOpenAiExitIp => 'OpenAI 出口 IP';

  String get aiOpenAiExitIpTooltip =>
      '通过 chatgpt.com/cdn-cgi/trace 实测得到的 OpenAI 出口 IP';

  String get aiProbeTest => '重新实测';

  String get aiSlowFiltered => '延迟过高已跳过';

  String get aiSlowSkippedShort => '延迟高跳过';

  String get aiStatusRegionBlocked => '地区受限';

  String get aiStatusWafBlocked => '风控拦截';

  String get aiStatusRateLimited => '429 限流';

  String get aiStatusDegraded => '波动';

  String get aiStatusUnknown => '待复核';

  String get aiWarpRiskTag => 'WARP 出口 · 易降智';

  String get aiStackSplitTag => '双栈送中风险';

  String get aiWsUnsupportedTag => '不支持 WS';

  String get aiHttp2Tag => 'H2';

  String get aiApiOkTag => 'API 放行';

  String get aiWsOkTag => 'WS';

  String aiJitterSummary(Object ms) => '抖动 ${ms}ms';

  String aiLossSummary(Object pct) => '丢包 $pct%';

  String aiHandshakeSummary(Object ms) => '握手 ${ms}ms';

  String aiPureTtfbSummary(Object ms) => '纯响应 ${ms}ms';

  String get aiOfficialOutageOpenAi => 'OpenAI 官服当前存在服务异常，节点检测结果仅供参考';

  String get aiOfficialOutageGoogle => 'Google AI 官服当前存在服务异常，节点检测结果仅供参考';

  String get aiOfficialOutageBoth => 'OpenAI 与 Google AI 官服当前均存在异常，已抑制误切换';

  String get aiLiveTrafficLabel => '真实流量监测';

  String get aiLiveTrafficTooltip => '近 5 分钟真实使用 AI 时的底层连接质量（零额外测速流量）';

  String aiLiveTrafficHealthy(Object n) => '正常 $n';

  String aiLiveTrafficAborted(Object n) => '异常断连 $n';

  String aiLiveTrafficRetrans(Object pct) => '重传 $pct%';

  String aiLiveTrafficRtt(Object ms) => 'TCP ${ms}ms';

  String aiLiveTrafficTimeouts(Object n) => '超时 $n 次';

  String get aiDeepCheckButton => '深度稳态检测';

  String get aiDeepCheckTooltip => '执行 4 秒 HTTP/2 长连接保活稳定性与强制 IPv4/IPv6 双栈地区检测';

  String get aiDeepChecking => '正在检测长连接与双栈...';

  String get aiDualStackLabel => 'Google 双栈';

  String aiDualStackSafeNoV6(Object v4) => 'IPv4 $v4 · 无 IPv6（安全）';

  String aiDualStackMatch(Object region) => 'IPv4 / IPv6 均为 $region（一致）';

  String aiDualStackSplit(Object v4, Object v6) =>
      'IPv4 $v4 · IPv6 $v6（双栈送中风险）';

  String get aiDualStackUnknown => '双栈检测未返回地区';

  String get aiSustainedLabel => '长连接保活';

  String get aiSustainedKeptAlive => '保活稳定';

  String get aiSustainedRedialed => '出现断连重连';

  String get aiSustainedFailed => '保活检测失败';

  String get ipOriginLabel => 'IP 属性';

  String get ipNativeLabel => '原生 IP';

  String ipBroadcastLabel(Object country) => '广播 IP（注册地 $country）';

  String get aiSplitUnlocked => '已触发机场后端分流解锁';

  String get aiSplitUnlockedTooltip =>
      'OpenAI 出口 IP 与节点默认出口 IP 不同，说明机场后端已对 AI 流量进行分流解锁';

  String get allCountries => '全部地区';

  String get bestFullInfoLayout => '最佳全信息布局';

  String get bestFullInfoLayoutSubtitle => '宽松布局 + 紧凑尺寸（显示最全推荐）';

  String get clearDailyTrafficHistory => '清空历史趋势';

  String get clearDailyTrafficHistoryTip => '确定要清空所有每日流量统计历史记录吗？';

  String get clearFilters => '清除筛选';

  String get clearGroupFilters => '清除本组筛选';

  String get groupFilteredEmpty => '当前筛选条件下暂无匹配节点';

  String get currentSession => '本次会话';

  String get dailyTrend => '每日趋势';

  String get filterAntigravity => 'Antigravity';

  String get filterAntigravityTooltip =>
      '仅显示 Antigravity 可用节点（实测 cloudcode-pa.googleapis.com）';

  String get filterByNameHint => '筛选节点名称...';

  String get filterCodex => 'ChatGPT/Codex';

  String get filterCodexTooltip =>
      '仅显示 ChatGPT/Codex 可用节点（实测 chatgpt.com 与 api.openai.com/v1/models）';

  String get filterGemini => 'Gemini';

  String get filterGeminiTooltip => '仅显示 Gemini 可用节点（实测 gemini.google.com）';

  String get dashboardTopBarChip => '首页显示';

  String get goToProxies => '前往代理页';

  String get hideFromDashboardTopBar => '取消在首页仪表盘顶部显示';

  String get layoutLooseFullInfoSubtitle => '展示完整 AI 网关、延迟与纯净度信息';

  String get manageProxyGroups => '管理代理组';

  String get noSelectedProxyGroups => '未选择任何代理组';

  String get showInDashboardTopBar => '在首页仪表盘顶部显示';

  String get preselectProxy => '预选此节点';

  String get preselectedProxy => '已预选';

  String get previewLoadFailed => '配置预览加载失败';

  String get profileActive => '当前已启用';

  String get profileViewing => '预览中';

  String get purityBlacklisted => '黑名单';

  String get purityClean => '纯净';

  String get purityDetails => '纯净度详情';

  String get purityFailed => '检测失败';

  String get purityGeminiBlocked => 'Gemini 受限';

  String get purityGoogleBot => '人机风控';

  String get purityGoogleCaptcha => '触发验证';

  String get purityGoogleRegion => 'Google 地区';

  String get purityGoogleRestricted => 'Google 受限';

  String get purityGoogleUnreachable => 'Google 不可达';

  String get purityNormal => '正常';

  String get purityNotTested => '未检测';

  String get purityQueued => '排队中';

  String get purityScoreLabel => '纯净度评分';

  String get purityServer => '机房';

  String get purityTest => '纯净度检测';

  String get purityTesting => '检测中';

  String get purityUnavailable => '不可用';

  String get resetSessionTraffic => '重置本次会话统计';

  String get retestDisplayedNodes => '重测当前显示节点';

  String get selectProxy => '切换为此节点';

  String get sizeCompactFullInfoSubtitle => '配合宽松布局以紧凑排版展示全部信息';

  String get sortAntigravityDelayTooltip => '按 Antigravity 实测延迟从低到高排序';

  String get sortByAntigravityDelay => 'Antigravity 延迟';

  String get sortByCodexDelay => 'ChatGPT/Codex 延迟';

  String get sortByDelay => 'URLTest 延迟';

  String get sortByGeminiDelay => 'Gemini 延迟';

  String get sortByPurity => '纯净度';

  String get sortCodexDelayTooltip => '按 ChatGPT/Codex 实测延迟从低到高排序';

  String get sortDelayTooltip => '按 URLTest 延迟从低到高排序';

  String get sortGeminiDelayTooltip => '按 Gemini 实测延迟从低到高排序';

  String get sortPurityTooltip => '按节点 IP 纯净度评分从高到低排序';

  String get noTrafficToday => '暂无今日消耗记录';

  String get todayTraffic => '今日流量';

  String get trafficOutbound => '出站';

  String get trafficStatistics => '流量统计';

  String aiCompositeDelayTooltip(Object delayMs, Object breakdown) {
    return 'AI 综合延迟 $delayMs ms（$breakdown）';
  }

  String aiDelayTooltipAg(Object delayMs) {
    return 'Antigravity 实测延迟 $delayMs ms';
  }

  String aiDelayTooltipCx(Object delayMs) {
    return 'ChatGPT/Codex 实测延迟 $delayMs ms';
  }

  String aiDelayTooltipGm(Object delayMs) {
    return 'Gemini 实测延迟 $delayMs ms';
  }

  String aiPillAgTooltip(Object status) {
    return 'Antigravity 网关实测（cloudcode-pa.googleapis.com）：$status';
  }

  String aiPillCxTooltip(Object status) {
    return 'ChatGPT/Codex 网关实测（api.openai.com/v1/models）：$status';
  }

  String aiPillGmTooltip(Object status) {
    return 'Gemini 网关实测（gemini.google.com）：$status';
  }

  String aiProbeSingleTooltip(Object target) {
    return '单独实测 $target';
  }

  String dailyTopHosts(Object day) {
    return '$day 热门域名';
  }

  String layoutRecommendedLabel(Object label) {
    return '$label（推荐）';
  }

  String previewingProfileBanner(Object viewed, Object active) {
    return '正在预览「$viewed」，当前运行配置仍为「$active」';
  }

  String previewingProfileOnlyBanner(Object viewed) {
    return '正在预览「$viewed」';
  }

  String purityGoogleMismatch(Object region) {
    return 'Google $region';
  }

  String purityRiskScore(Object score) {
    return '风险 $score';
  }

  String purityScore(Object score) {
    return '$score分';
  }

  String trafficConnectionsCount(Object count) {
    return '$count 次连接';
  }

  String trafficDaysRange(Object days) {
    return '$days 天';
  }

  String get aiDualTrack => 'AI 三轨分流';

  String get aiDualTrackShort => 'AI 分流';

  String get aiDualTrackTooltip =>
      '开启 AI 三轨自动分流：Antigravity、Gemini 与 OpenAI 独立粘性锁点，并前置禁 QUIC（UDP 443）避免流式卡顿';

  String aiDualTrackProfileTooltip(bool enabled) =>
      enabled ? '此订阅已开启 AI 三轨分流（点击关闭）' : '此订阅已关闭 AI 三轨分流（点击开启）';

  String get aiDualTrackPending => '待优选';

  String get aiDualTrackManualTag => '手动指定';

  String get aiDualTrackAutoTag => '粘性锁定';

  String get aiDualTrackFallbackDesc => '尚未锁点，当前跟随主策略组兜底';

  String get aiReoptimize => '重新优选';

  String get aiReoptimizeTooltip =>
      '立即按当前实测数据强制重选最优 AI 节点（仅从对应策略组筛选范围内挑选）；若尚无探测数据则自动触发 AI 探测';

  String get aiDualTrackNoFilteredCandidates => '当前筛选条件下暂无可用 AI 节点';

  String get aiSwitchStay => '留在原地';

  String get aiSwitchNow => '切换过去';

  String get aiSwitchStatusUnavailable => '已不可用';

  String aiSwitchStatusDelay(Object delayMs) {
    return '$delayMs ms';
  }

  String aiSwitchSuggestionUnavailableTitle(Object group) {
    return '$group 节点已不可用';
  }

  String aiSwitchSuggestionDegradedTitle(Object group) {
    return '$group 节点延迟偏高';
  }

  String aiSwitchSuggestionCurrentLabel(Object node, Object detail) {
    return '当前：$node（$detail）';
  }

  String aiSwitchSuggestionTargetLabel(Object node, Object delayMs) {
    return '建议：$node（$delayMs ms）';
  }

  String aiSwitchSuggestionBannerText(
    Object group,
    Object current,
    Object target,
    Object delayMs,
  ) {
    return '$group 当前「$current」状态不佳，建议切换至「$target」（$delayMs ms）';
  }

  String aiDualTrackAntigravityTooltip(Object target, Object detail) {
    return 'AI-Antigravity 通道：$target（$detail）';
  }

  String aiDualTrackGeminiTooltip(Object target, Object detail) {
    return 'AI-Gemini 通道：$target（$detail）';
  }

  String aiDualTrackOpenAiTooltip(Object target, Object detail) {
    return 'AI-OpenAI 通道（ChatGPT / Codex）：$target（$detail）';
  }

  String aiDualTrackChannelStatus(Object mode, Object delayMs) {
    return '$mode · $delayMs ms';
  }

  String urlTestDelayTooltip(Object delayMs) {
    return 'URLTest 延迟 $delayMs ms（点击重测）';
  }

  String tunConflictBanner(Object adapters) {
    return '检测到其他代理虚拟网卡（$adapters）正在运行，可能与 TUN 冲突导致无法上网，请先彻底退出对应软件或改用系统代理';
  }

  String tunConflictTileSubtitle(Object adapters) {
    return '与 $adapters 冲突';
  }

  String tunConflictNotice(Object adapters) {
    return '检测到其他代理虚拟网卡（$adapters）正在运行，可能与 FlClash 的 TUN 冲突导致打不开网页，请先彻底退出对应软件或改用系统代理';
  }

  String get switchToSystemProxy => '改用系统代理';

  String get recheck => '重新检测';

  String proxyNotStartedModeBanner(Object mode) {
    return '已切换为$mode模式，当前代理尚未启动，点击此处或首页启动按钮后生效';
  }

  String proxyNotStartedTakeoverBanner(Object target) {
    return '已开启$target，当前代理尚未启动，点击此处或首页启动按钮后生效';
  }

  String get proxyNotStartedNotice => '代理尚未启动：节点延迟与 GM 等状态仅为直连探测，浏览器流量尚未接管';

  String get proxyNotStartedChipLabel => '代理未启动 · 点此启动';

  String get proxyNoTakeoverNotice => '代理已运行，但系统代理与 TUN 均未开启，浏览器流量不会经过代理';

  String get startNow => '立即启动';

  String get enableSystemProxyNow => '开启系统代理';

  String get updateAllProfiles => '更新全部订阅';

  String get updateProfile => '更新此订阅';

  String get aiAutoProbe => 'AI 自动检测';

  String get aiAutoProbeShort => 'AI 自动';

  String get aiAutoProbeProbing => 'AI 检测中';

  String get aiAutoProbeNeverChecked => '未检测';

  String get aiAutoProbeToggleOn => '开启自动检测';

  String get aiAutoProbeToggleOff => '关闭自动检测';

  String get aiAutoProbeNow => '立即检测当前订阅';

  String get aiAutoProbeCustomInterval => '自定义间隔…';

  String get aiAutoProbeCustomIntervalTitle => '自定义自动检测间隔';

  String get aiAutoProbeCustomIntervalHint => '间隔分钟数（5–1440）';

  String get aiAutoProbeCustomIntervalInvalid => '请输入 5 到 1440 之间的整数';

  String aiAutoProbeEveryMinutes(Object minutes) {
    return '每 $minutes 分钟';
  }

  String aiAutoProbeIntervalShort(Object minutes) {
    return '$minutes分';
  }

  String aiAutoProbeMinutesAgo(Object minutes) {
    return '$minutes 分钟前';
  }

  String aiAutoProbeLastChecked(Object ago) {
    return '上次检测：$ago';
  }

  String aiAutoProbeCurrentCustom(Object minutes) {
    return '当前：$minutes 分钟';
  }

  String aiAutoProbeTooltipEnabled(Object minutes, Object lastChecked) {
    return '已开启：每隔 $minutes 分钟自动检测当前订阅 AI 网关可用性（$lastChecked）';
  }

  String aiAutoProbeTooltipDisabled(Object lastChecked) {
    return '已关闭：点击开启并设置当前订阅 AI 网关自动检测间隔（$lastChecked）';
  }

  String get sortByDownloadSpeed => '按下载速度';

  String get sortByUploadSpeed => '按上传速度';

  String get speedTest => '测网速';

  String get speedTestRetest => '重新测速';

  String get speedTestStop => '停止测速';

  String get speedTestSettings => '测速设置';

  String get speedTestNotConfigured => '未配置测速地址';

  String get speedTestClearResults => '清空测速结果';

  String get speedTestRunning => '测速中';

  String get speedTestQueued => '排队中';

  String get speedTestFailed => '测速失败';

  String get speedTestPartialTag => '限时估算';

  String get speedTestAuthFailedShort => '密钥无效';

  String get speedTestAuthFailedBanner => '测速认证失败，请检查访问密钥是否与 VPS 一致';

  String get speedTestUploadUnsupported => '服务端不支持上传';

  String get speedTestDownloadLabel => '下载速度';

  String get speedTestUploadLabel => '上传速度';

  String get speedTestTtfbLabel => '首包延迟';

  String get speedTestTargetLabel => '测速服务';

  String get speedTestSection => '节点网速';

  String get speedTestNotTestedHint => '开箱即用，点击下方按钮实测该节点的下载与上传速度';

  String get speedTestBuiltInServer => '内置测速源 (Cloudflare)';

  String get speedTestLandingLabel => '经由落地 VPS';

  String get speedTestLandingAuto => '自动匹配关联 VPS';

  String get speedTestLandingNone => '不经过落地（直测本节点）';

  String get speedTestChainLabel => '测速链路';

  String get speedTestUrlLabel => '自定义测速地址';

  String get speedTestUrlHint => '留空默认使用内置测速源（免配置）';

  String get speedTestUrlInvalid => '请输入有效的 http:// 或 https:// 地址';

  String get speedTestTokenLabel => '访问密钥';

  String get speedTestTokenHint => '可选，防止他人消耗 VPS 流量';

  String get speedTestGenerateToken => '随机生成密钥';

  String get speedTestSizeLabel => '单向测速流量';

  String get speedTestSizeInputHint => '1–100（MB）';

  String get speedTestSizeInvalid => '单向测速流量请输入 1 到 100 之间的整数（MB）';

  String get speedTestCustomSize => '自定义流量…';

  String get speedTestCustomSizeTitle => '自定义单向测速流量';

  String get speedTestTimeoutLabel => '单向超时上限';

  String get speedTestEnableDownload => '测试下载速度';

  String get speedTestEnableUpload => '测试上传速度';

  String get speedTestSkipCertVerify => '跳过 HTTPS 证书校验';

  String get speedTestDirectionHint => '下载与上传至少开启一项';

  String get speedTestVpsGuideSection => 'VPS 服务端快速部署';

  String get speedTestCopyVpsScript => '复制 VPS 测速服务部署命令';

  String get speedTestCopyVpsScriptSubtitle =>
      '零依赖 Python 3 服务，已自动填入当前密钥，粘贴到 VPS 终端运行即可';

  String get speedTestVpsScriptCopied => '已复制 VPS 测速服务部署命令';

  String speedTestTopNodes(Object count) {
    return '顺序测速前 $count 个节点';
  }

  String speedTestAllNodes(Object count) {
    return '顺序测速当前全部 $count 个节点';
  }

  String speedTestTrafficHint(Object mb) {
    return '逐个排队测速 · 最多约 $mb MB';
  }

  String speedTestRunningProgress(Object done, Object total) {
    return '正在测速 ($done/$total)，点击停止';
  }

  String speedTestConfigSummary(Object host, Object sizeMb, Object directions) {
    return '$host · $sizeMb MB · $directions';
  }

  String get speedTestDirectionsBoth => '下载+上传';

  String get speedTestDirectionsDownloadOnly => '仅下载';

  String get speedTestDirectionsUploadOnly => '仅上传';

  String speedTestSeconds(Object seconds) {
    return '$seconds 秒';
  }

  String speedTestMegabytes(Object mb) {
    return '$mb MB';
  }

  String get autoSelectTitle => '定时择优';

  String get autoSelectToggleOn => '开启定时择优';

  String get autoSelectToggleOff => '关闭定时择优';

  String get autoSelectRunNow => '立即测速并择优';

  String get autoSelectStop => '停止定时择优';

  String get autoSelectSettings => '定时择优设置';

  String get autoSelectIntervalLabel => '定时周期';

  String get autoSelectCustomInterval => '自定义周期…';

  String get autoSelectCustomIntervalTitle => '自定义定时择优周期';

  String get autoSelectCustomIntervalHint => '间隔分钟数（10–1440）';

  String get autoSelectCustomIntervalInvalid => '请输入 10 到 1440 之间的整数';

  String autoSelectEveryMinutes(Object minutes) {
    final value = minutes is int ? minutes : int.tryParse('$minutes') ?? 0;
    if (value >= 60 && value % 60 == 0) {
      return '每 ${value ~/ 60} 小时';
    }
    return '每 $minutes 分钟';
  }

  String autoSelectIntervalShort(Object minutes) {
    final value = minutes is int ? minutes : int.tryParse('$minutes') ?? 0;
    if (value >= 60 && value % 60 == 0) {
      return '${value ~/ 60}h';
    }
    return '${minutes}m';
  }

  String autoSelectChipEnabled(Object intervalShort) {
    return '定时择优 · $intervalShort';
  }

  String get autoSelectWaitingIdle => '等待空闲';

  String get autoSelectYielded => '网络繁忙·避让中';

  String autoSelectScreeningProgress(Object done, Object total) {
    return '海选 $done/$total';
  }

  String autoSelectSpeedProgress(Object done, Object total) {
    return '测速 $done/$total';
  }

  String autoSelectRunningTooltip(Object stage) {
    return '定时择优 · $stage（点击停止）';
  }

  String autoSelectEnabledSummary(Object interval, Object pref) {
    return '$interval · $pref';
  }

  String get autoSelectDisabledSummary => '空闲时自动测延迟与网速并切换最佳节点';

  String get autoSelectPreferenceLabel => '择优偏好';

  String get autoSelectPrefLowLatency => '低延迟优先（推荐）';

  String get autoSelectPrefBalanced => '均衡';

  String get autoSelectPrefHighBandwidth => '高带宽优先';

  String get autoSelectPrefLowLatencyDesc =>
      '延迟与首包 50% · 下载 25% · 上传 15% · 稳定度 10%';

  String get autoSelectPrefBalancedDesc =>
      '延迟与首包 40% · 下载 35% · 上传 15% · 稳定度 10%';

  String get autoSelectPrefHighBandwidthDesc =>
      '延迟与首包 25% · 下载 50% · 上传 15% · 稳定度 10%';

  String get autoSelectSectionSchedule => '定时与偏好';

  String get autoSelectSectionSpeed => '两阶段测速策略';

  String get autoSelectSectionIdle => '空闲判定与防抖保护';

  String get autoSelectSectionHistory => '近期择优记录';

  String get autoSelectTopCandidatesLabel => '复赛测速节点数';

  String autoSelectCandidatesCount(Object count) {
    return '前 $count 个（含当前节点）';
  }

  String get autoSelectSizeLabel => '单向测速包大小';

  String get autoSelectTestUploadLabel => '同时测上传速度';

  String get autoSelectTestUploadSubtitle => '写代码、发上下文与推送代码建议开启';

  String get autoSelectRespectFilterLabel => '仅在当前筛选范围内择优';

  String get autoSelectRespectFilterSubtitle => '开启后会遵守本组当前的地区或筛选条件';

  String get autoSelectIdleThresholdLabel => '空闲网速阈值';

  String autoSelectKbps(Object kbps) {
    return '≤ $kbps KB/s';
  }

  String get autoSelectIdleWindowLabel => '连续空闲观察时长';

  String get autoSelectSwitchMarginLabel => '切换保护分差';

  String autoSelectPoints(Object points) {
    return '高出 $points 分才切换';
  }

  String get autoSelectManualCooldownLabel => '手动选节点冷静期';

  String get autoSelectManualCooldownOff => '不限制';

  String autoSelectManualCooldownMinutes(Object minutes) {
    return '$minutes 分钟内不覆盖';
  }

  String get autoSelectWifiOnlyLabel => '仅在 Wi-Fi 下自动测速';

  String get autoSelectWifiOnlySubtitle => '使用蜂窝移动网络时自动跳过定时测速';

  String get autoSelectClearHistory => '清空择优记录';

  String get autoSelectHistoryEmpty => '暂无择优记录';

  String get autoSelectOutcomeSwitched => '已自动切换';

  String get autoSelectOutcomeUnavailableSwitched => '原节点异常，已切换';

  String get autoSelectOutcomeKeptCurrent => '保持当前节点';

  String get autoSelectOutcomeAllFailed => '全部节点测试失败，保持原节点';

  String get autoSelectOutcomeYielded => '检测到用网高峰，已暂停避让';

  String get autoSelectOutcomeManualCooldown => '手动锁定期内，保持当前节点';

  String get autoSelectOutcomeNonWifi => '当前非 Wi-Fi，已跳过';

  String get autoSelectOutcomeNoCandidates => '无可测候选节点';

  String autoSelectSwitchedBannerWithOld(
    Object group,
    Object proxy,
    Object score,
    Object delayMs,
    Object speed,
    Object oldScore,
  ) {
    return '$group 已优选至 $proxy（$score分 · ${delayMs}ms / $speed，原节点 $oldScore分）';
  }

  String autoSelectSwitchedBanner(
    Object group,
    Object proxy,
    Object score,
    Object delayMs,
    Object speed,
  ) {
    return '$group 已优选至 $proxy（$score分 · ${delayMs}ms / $speed）';
  }

  String autoSelectKeptCurrentBanner(Object group, Object proxy, Object score) {
    return '$group 当前节点 $proxy 保持最佳（$score分），无需切换';
  }

  String autoSelectAllFailedBanner(Object group) {
    return '$group 本轮择优测速全部失败，已保持原节点不动';
  }

  String autoSelectScoreBadge(Object score) {
    return '$score分';
  }
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'zh';

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  return const AppLocalizations();
}
