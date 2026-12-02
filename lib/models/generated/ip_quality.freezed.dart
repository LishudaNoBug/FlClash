// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of '../ip_quality.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$IpQualitySourceReport {

 IpQualitySource get source; IpType? get type; String? get organization; String? get isp; String? get countryCode; int? get asn; bool get isProxy; bool get isVpn; bool get isTor; bool get isAbuser; bool get isBlacklisted; bool get isServer; int? get riskScore;
/// Create a copy of IpQualitySourceReport
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$IpQualitySourceReportCopyWith<IpQualitySourceReport> get copyWith => _$IpQualitySourceReportCopyWithImpl<IpQualitySourceReport>(this as IpQualitySourceReport, _$identity);

  /// Serializes this IpQualitySourceReport to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as IpQualitySourceReport;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is IpQualitySourceReport&&(identical(other.source, _this.source) || other.source == _this.source)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.organization, _this.organization) || other.organization == _this.organization)&&(identical(other.isp, _this.isp) || other.isp == _this.isp)&&(identical(other.countryCode, _this.countryCode) || other.countryCode == _this.countryCode)&&(identical(other.asn, _this.asn) || other.asn == _this.asn)&&(identical(other.isProxy, _this.isProxy) || other.isProxy == _this.isProxy)&&(identical(other.isVpn, _this.isVpn) || other.isVpn == _this.isVpn)&&(identical(other.isTor, _this.isTor) || other.isTor == _this.isTor)&&(identical(other.isAbuser, _this.isAbuser) || other.isAbuser == _this.isAbuser)&&(identical(other.isBlacklisted, _this.isBlacklisted) || other.isBlacklisted == _this.isBlacklisted)&&(identical(other.isServer, _this.isServer) || other.isServer == _this.isServer)&&(identical(other.riskScore, _this.riskScore) || other.riskScore == _this.riskScore));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as IpQualitySourceReport;
  return Object.hash(runtimeType,_this.source,_this.type,_this.organization,_this.isp,_this.countryCode,_this.asn,_this.isProxy,_this.isVpn,_this.isTor,_this.isAbuser,_this.isBlacklisted,_this.isServer,_this.riskScore);
}

@override
String toString() {
  final _this = this as IpQualitySourceReport;
  return 'IpQualitySourceReport(source: ${_this.source}, type: ${_this.type}, organization: ${_this.organization}, isp: ${_this.isp}, countryCode: ${_this.countryCode}, asn: ${_this.asn}, isProxy: ${_this.isProxy}, isVpn: ${_this.isVpn}, isTor: ${_this.isTor}, isAbuser: ${_this.isAbuser}, isBlacklisted: ${_this.isBlacklisted}, isServer: ${_this.isServer}, riskScore: ${_this.riskScore})';
}


}

/// @nodoc
abstract mixin class $IpQualitySourceReportCopyWith<$Res>  {
  factory $IpQualitySourceReportCopyWith(IpQualitySourceReport value, $Res Function(IpQualitySourceReport) _then) = _$IpQualitySourceReportCopyWithImpl;
@useResult
$Res call({
 IpQualitySource source, IpType? type, String? organization, String? isp, String? countryCode, int? asn, bool isProxy, bool isVpn, bool isTor, bool isAbuser, bool isBlacklisted, bool isServer, int? riskScore
});




}
/// @nodoc
class _$IpQualitySourceReportCopyWithImpl<$Res>
    implements $IpQualitySourceReportCopyWith<$Res> {
  _$IpQualitySourceReportCopyWithImpl(this._self, this._then);

  final IpQualitySourceReport _self;
  final $Res Function(IpQualitySourceReport) _then;

/// Create a copy of IpQualitySourceReport
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? source = null,Object? type = freezed,Object? organization = freezed,Object? isp = freezed,Object? countryCode = freezed,Object? asn = freezed,Object? isProxy = null,Object? isVpn = null,Object? isTor = null,Object? isAbuser = null,Object? isBlacklisted = null,Object? isServer = null,Object? riskScore = freezed,}) {
  return _then(IpQualitySourceReport(
source: null == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as IpQualitySource,type: freezed == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as IpType?,organization: freezed == organization ? _self.organization : organization // ignore: cast_nullable_to_non_nullable
as String?,isp: freezed == isp ? _self.isp : isp // ignore: cast_nullable_to_non_nullable
as String?,countryCode: freezed == countryCode ? _self.countryCode : countryCode // ignore: cast_nullable_to_non_nullable
as String?,asn: freezed == asn ? _self.asn : asn // ignore: cast_nullable_to_non_nullable
as int?,isProxy: null == isProxy ? _self.isProxy : isProxy // ignore: cast_nullable_to_non_nullable
as bool,isVpn: null == isVpn ? _self.isVpn : isVpn // ignore: cast_nullable_to_non_nullable
as bool,isTor: null == isTor ? _self.isTor : isTor // ignore: cast_nullable_to_non_nullable
as bool,isAbuser: null == isAbuser ? _self.isAbuser : isAbuser // ignore: cast_nullable_to_non_nullable
as bool,isBlacklisted: null == isBlacklisted ? _self.isBlacklisted : isBlacklisted // ignore: cast_nullable_to_non_nullable
as bool,isServer: null == isServer ? _self.isServer : isServer // ignore: cast_nullable_to_non_nullable
as bool,riskScore: freezed == riskScore ? _self.riskScore : riskScore // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}

}


/// Adds pattern-matching-related methods to [IpQualitySourceReport].
extension IpQualitySourceReportPatterns on IpQualitySourceReport {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _IpQualitySourceReport value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _IpQualitySourceReport() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _IpQualitySourceReport value)  $default,){
final _that = this;
switch (_that) {
case _IpQualitySourceReport():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _IpQualitySourceReport value)?  $default,){
final _that = this;
switch (_that) {
case _IpQualitySourceReport() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( IpQualitySource source,  IpType? type,  String? organization,  String? isp,  String? countryCode,  int? asn,  bool isProxy,  bool isVpn,  bool isTor,  bool isAbuser,  bool isBlacklisted,  bool isServer,  int? riskScore)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _IpQualitySourceReport() when $default != null:
return $default(_that.source,_that.type,_that.organization,_that.isp,_that.countryCode,_that.asn,_that.isProxy,_that.isVpn,_that.isTor,_that.isAbuser,_that.isBlacklisted,_that.isServer,_that.riskScore);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( IpQualitySource source,  IpType? type,  String? organization,  String? isp,  String? countryCode,  int? asn,  bool isProxy,  bool isVpn,  bool isTor,  bool isAbuser,  bool isBlacklisted,  bool isServer,  int? riskScore)  $default,) {final _that = this;
switch (_that) {
case _IpQualitySourceReport():
return $default(_that.source,_that.type,_that.organization,_that.isp,_that.countryCode,_that.asn,_that.isProxy,_that.isVpn,_that.isTor,_that.isAbuser,_that.isBlacklisted,_that.isServer,_that.riskScore);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( IpQualitySource source,  IpType? type,  String? organization,  String? isp,  String? countryCode,  int? asn,  bool isProxy,  bool isVpn,  bool isTor,  bool isAbuser,  bool isBlacklisted,  bool isServer,  int? riskScore)?  $default,) {final _that = this;
switch (_that) {
case _IpQualitySourceReport() when $default != null:
return $default(_that.source,_that.type,_that.organization,_that.isp,_that.countryCode,_that.asn,_that.isProxy,_that.isVpn,_that.isTor,_that.isAbuser,_that.isBlacklisted,_that.isServer,_that.riskScore);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _IpQualitySourceReport implements IpQualitySourceReport {
  const _IpQualitySourceReport({required this.source, this.type, this.organization, this.isp, this.countryCode, this.asn, this.isProxy = false, this.isVpn = false, this.isTor = false, this.isAbuser = false, this.isBlacklisted = false, this.isServer = false, this.riskScore});
  factory _IpQualitySourceReport.fromJson(Map<String, dynamic> json) => _$IpQualitySourceReportFromJson(json);

@override final  IpQualitySource source;
@override final  IpType? type;
@override final  String? organization;
@override final  String? isp;
@override final  String? countryCode;
@override final  int? asn;
@override@JsonKey() final  bool isProxy;
@override@JsonKey() final  bool isVpn;
@override@JsonKey() final  bool isTor;
@override@JsonKey() final  bool isAbuser;
@override@JsonKey() final  bool isBlacklisted;
@override@JsonKey() final  bool isServer;
@override final  int? riskScore;

/// Create a copy of IpQualitySourceReport
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$IpQualitySourceReportCopyWith<_IpQualitySourceReport> get copyWith => __$IpQualitySourceReportCopyWithImpl<_IpQualitySourceReport>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$IpQualitySourceReportToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _IpQualitySourceReport&&(identical(other.source, source) || other.source == source)&&(identical(other.type, type) || other.type == type)&&(identical(other.organization, organization) || other.organization == organization)&&(identical(other.isp, isp) || other.isp == isp)&&(identical(other.countryCode, countryCode) || other.countryCode == countryCode)&&(identical(other.asn, asn) || other.asn == asn)&&(identical(other.isProxy, isProxy) || other.isProxy == isProxy)&&(identical(other.isVpn, isVpn) || other.isVpn == isVpn)&&(identical(other.isTor, isTor) || other.isTor == isTor)&&(identical(other.isAbuser, isAbuser) || other.isAbuser == isAbuser)&&(identical(other.isBlacklisted, isBlacklisted) || other.isBlacklisted == isBlacklisted)&&(identical(other.isServer, isServer) || other.isServer == isServer)&&(identical(other.riskScore, riskScore) || other.riskScore == riskScore));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,source,type,organization,isp,countryCode,asn,isProxy,isVpn,isTor,isAbuser,isBlacklisted,isServer,riskScore);
}

@override
String toString() {
    return 'IpQualitySourceReport(source: $source, type: $type, organization: $organization, isp: $isp, countryCode: $countryCode, asn: $asn, isProxy: $isProxy, isVpn: $isVpn, isTor: $isTor, isAbuser: $isAbuser, isBlacklisted: $isBlacklisted, isServer: $isServer, riskScore: $riskScore)';
}


}

/// @nodoc
abstract mixin class _$IpQualitySourceReportCopyWith<$Res> implements $IpQualitySourceReportCopyWith<$Res> {
  factory _$IpQualitySourceReportCopyWith(_IpQualitySourceReport value, $Res Function(_IpQualitySourceReport) _then) = __$IpQualitySourceReportCopyWithImpl;
@override @useResult
$Res call({
 IpQualitySource source, IpType? type, String? organization, String? isp, String? countryCode, int? asn, bool isProxy, bool isVpn, bool isTor, bool isAbuser, bool isBlacklisted, bool isServer, int? riskScore
});




}
/// @nodoc
class __$IpQualitySourceReportCopyWithImpl<$Res>
    implements _$IpQualitySourceReportCopyWith<$Res> {
  __$IpQualitySourceReportCopyWithImpl(this._self, this._then);

  final _IpQualitySourceReport _self;
  final $Res Function(_IpQualitySourceReport) _then;

/// Create a copy of IpQualitySourceReport
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? source = null,Object? type = freezed,Object? organization = freezed,Object? isp = freezed,Object? countryCode = freezed,Object? asn = freezed,Object? isProxy = null,Object? isVpn = null,Object? isTor = null,Object? isAbuser = null,Object? isBlacklisted = null,Object? isServer = null,Object? riskScore = freezed,}) {
  return _then(_IpQualitySourceReport(
source: null == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as IpQualitySource,type: freezed == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as IpType?,organization: freezed == organization ? _self.organization : organization // ignore: cast_nullable_to_non_nullable
as String?,isp: freezed == isp ? _self.isp : isp // ignore: cast_nullable_to_non_nullable
as String?,countryCode: freezed == countryCode ? _self.countryCode : countryCode // ignore: cast_nullable_to_non_nullable
as String?,asn: freezed == asn ? _self.asn : asn // ignore: cast_nullable_to_non_nullable
as int?,isProxy: null == isProxy ? _self.isProxy : isProxy // ignore: cast_nullable_to_non_nullable
as bool,isVpn: null == isVpn ? _self.isVpn : isVpn // ignore: cast_nullable_to_non_nullable
as bool,isTor: null == isTor ? _self.isTor : isTor // ignore: cast_nullable_to_non_nullable
as bool,isAbuser: null == isAbuser ? _self.isAbuser : isAbuser // ignore: cast_nullable_to_non_nullable
as bool,isBlacklisted: null == isBlacklisted ? _self.isBlacklisted : isBlacklisted // ignore: cast_nullable_to_non_nullable
as bool,isServer: null == isServer ? _self.isServer : isServer // ignore: cast_nullable_to_non_nullable
as bool,riskScore: freezed == riskScore ? _self.riskScore : riskScore // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}


}


/// @nodoc
mixin _$IpQuality {

 String get ip; IpQualitySource get source; IpType get type; String? get organization; String? get isp; String? get countryCode; String? get registeredCountry; int? get asn; int? get riskScore; int? get scamalyticsScore; bool get isProxy; bool get isVpn; bool get isTor; bool get isAbuser; bool get isBlacklisted; bool get isServer; List<IpQualitySourceReport> get sourceReports;
/// Create a copy of IpQuality
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$IpQualityCopyWith<IpQuality> get copyWith => _$IpQualityCopyWithImpl<IpQuality>(this as IpQuality, _$identity);

  /// Serializes this IpQuality to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as IpQuality;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is IpQuality&&(identical(other.ip, _this.ip) || other.ip == _this.ip)&&(identical(other.source, _this.source) || other.source == _this.source)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.organization, _this.organization) || other.organization == _this.organization)&&(identical(other.isp, _this.isp) || other.isp == _this.isp)&&(identical(other.countryCode, _this.countryCode) || other.countryCode == _this.countryCode)&&(identical(other.registeredCountry, _this.registeredCountry) || other.registeredCountry == _this.registeredCountry)&&(identical(other.asn, _this.asn) || other.asn == _this.asn)&&(identical(other.riskScore, _this.riskScore) || other.riskScore == _this.riskScore)&&(identical(other.scamalyticsScore, _this.scamalyticsScore) || other.scamalyticsScore == _this.scamalyticsScore)&&(identical(other.isProxy, _this.isProxy) || other.isProxy == _this.isProxy)&&(identical(other.isVpn, _this.isVpn) || other.isVpn == _this.isVpn)&&(identical(other.isTor, _this.isTor) || other.isTor == _this.isTor)&&(identical(other.isAbuser, _this.isAbuser) || other.isAbuser == _this.isAbuser)&&(identical(other.isBlacklisted, _this.isBlacklisted) || other.isBlacklisted == _this.isBlacklisted)&&(identical(other.isServer, _this.isServer) || other.isServer == _this.isServer)&&const DeepCollectionEquality().equals(other.sourceReports, _this.sourceReports));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as IpQuality;
  return Object.hash(runtimeType,_this.ip,_this.source,_this.type,_this.organization,_this.isp,_this.countryCode,_this.registeredCountry,_this.asn,_this.riskScore,_this.scamalyticsScore,_this.isProxy,_this.isVpn,_this.isTor,_this.isAbuser,_this.isBlacklisted,_this.isServer,const DeepCollectionEquality().hash(_this.sourceReports));
}

@override
String toString() {
  final _this = this as IpQuality;
  return 'IpQuality(ip: ${_this.ip}, source: ${_this.source}, type: ${_this.type}, organization: ${_this.organization}, isp: ${_this.isp}, countryCode: ${_this.countryCode}, registeredCountry: ${_this.registeredCountry}, asn: ${_this.asn}, riskScore: ${_this.riskScore}, scamalyticsScore: ${_this.scamalyticsScore}, isProxy: ${_this.isProxy}, isVpn: ${_this.isVpn}, isTor: ${_this.isTor}, isAbuser: ${_this.isAbuser}, isBlacklisted: ${_this.isBlacklisted}, isServer: ${_this.isServer}, sourceReports: ${_this.sourceReports})';
}


}

/// @nodoc
abstract mixin class $IpQualityCopyWith<$Res>  {
  factory $IpQualityCopyWith(IpQuality value, $Res Function(IpQuality) _then) = _$IpQualityCopyWithImpl;
@useResult
$Res call({
 String ip, IpQualitySource source, IpType type, String? organization, String? isp, String? countryCode, String? registeredCountry, int? asn, int? riskScore, int? scamalyticsScore, bool isProxy, bool isVpn, bool isTor, bool isAbuser, bool isBlacklisted, bool isServer, List<IpQualitySourceReport> sourceReports
});




}
/// @nodoc
class _$IpQualityCopyWithImpl<$Res>
    implements $IpQualityCopyWith<$Res> {
  _$IpQualityCopyWithImpl(this._self, this._then);

  final IpQuality _self;
  final $Res Function(IpQuality) _then;

/// Create a copy of IpQuality
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? ip = null,Object? source = null,Object? type = null,Object? organization = freezed,Object? isp = freezed,Object? countryCode = freezed,Object? registeredCountry = freezed,Object? asn = freezed,Object? riskScore = freezed,Object? scamalyticsScore = freezed,Object? isProxy = null,Object? isVpn = null,Object? isTor = null,Object? isAbuser = null,Object? isBlacklisted = null,Object? isServer = null,Object? sourceReports = null,}) {
  return _then(IpQuality(
ip: null == ip ? _self.ip : ip // ignore: cast_nullable_to_non_nullable
as String,source: null == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as IpQualitySource,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as IpType,organization: freezed == organization ? _self.organization : organization // ignore: cast_nullable_to_non_nullable
as String?,isp: freezed == isp ? _self.isp : isp // ignore: cast_nullable_to_non_nullable
as String?,countryCode: freezed == countryCode ? _self.countryCode : countryCode // ignore: cast_nullable_to_non_nullable
as String?,registeredCountry: freezed == registeredCountry ? _self.registeredCountry : registeredCountry // ignore: cast_nullable_to_non_nullable
as String?,asn: freezed == asn ? _self.asn : asn // ignore: cast_nullable_to_non_nullable
as int?,riskScore: freezed == riskScore ? _self.riskScore : riskScore // ignore: cast_nullable_to_non_nullable
as int?,scamalyticsScore: freezed == scamalyticsScore ? _self.scamalyticsScore : scamalyticsScore // ignore: cast_nullable_to_non_nullable
as int?,isProxy: null == isProxy ? _self.isProxy : isProxy // ignore: cast_nullable_to_non_nullable
as bool,isVpn: null == isVpn ? _self.isVpn : isVpn // ignore: cast_nullable_to_non_nullable
as bool,isTor: null == isTor ? _self.isTor : isTor // ignore: cast_nullable_to_non_nullable
as bool,isAbuser: null == isAbuser ? _self.isAbuser : isAbuser // ignore: cast_nullable_to_non_nullable
as bool,isBlacklisted: null == isBlacklisted ? _self.isBlacklisted : isBlacklisted // ignore: cast_nullable_to_non_nullable
as bool,isServer: null == isServer ? _self.isServer : isServer // ignore: cast_nullable_to_non_nullable
as bool,sourceReports: null == sourceReports ? _self.sourceReports : sourceReports // ignore: cast_nullable_to_non_nullable
as List<IpQualitySourceReport>,
  ));
}

}


/// Adds pattern-matching-related methods to [IpQuality].
extension IpQualityPatterns on IpQuality {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _IpQuality value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _IpQuality() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _IpQuality value)  $default,){
final _that = this;
switch (_that) {
case _IpQuality():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _IpQuality value)?  $default,){
final _that = this;
switch (_that) {
case _IpQuality() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String ip,  IpQualitySource source,  IpType type,  String? organization,  String? isp,  String? countryCode,  String? registeredCountry,  int? asn,  int? riskScore,  int? scamalyticsScore,  bool isProxy,  bool isVpn,  bool isTor,  bool isAbuser,  bool isBlacklisted,  bool isServer,  List<IpQualitySourceReport> sourceReports)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _IpQuality() when $default != null:
return $default(_that.ip,_that.source,_that.type,_that.organization,_that.isp,_that.countryCode,_that.registeredCountry,_that.asn,_that.riskScore,_that.scamalyticsScore,_that.isProxy,_that.isVpn,_that.isTor,_that.isAbuser,_that.isBlacklisted,_that.isServer,_that.sourceReports);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String ip,  IpQualitySource source,  IpType type,  String? organization,  String? isp,  String? countryCode,  String? registeredCountry,  int? asn,  int? riskScore,  int? scamalyticsScore,  bool isProxy,  bool isVpn,  bool isTor,  bool isAbuser,  bool isBlacklisted,  bool isServer,  List<IpQualitySourceReport> sourceReports)  $default,) {final _that = this;
switch (_that) {
case _IpQuality():
return $default(_that.ip,_that.source,_that.type,_that.organization,_that.isp,_that.countryCode,_that.registeredCountry,_that.asn,_that.riskScore,_that.scamalyticsScore,_that.isProxy,_that.isVpn,_that.isTor,_that.isAbuser,_that.isBlacklisted,_that.isServer,_that.sourceReports);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String ip,  IpQualitySource source,  IpType type,  String? organization,  String? isp,  String? countryCode,  String? registeredCountry,  int? asn,  int? riskScore,  int? scamalyticsScore,  bool isProxy,  bool isVpn,  bool isTor,  bool isAbuser,  bool isBlacklisted,  bool isServer,  List<IpQualitySourceReport> sourceReports)?  $default,) {final _that = this;
switch (_that) {
case _IpQuality() when $default != null:
return $default(_that.ip,_that.source,_that.type,_that.organization,_that.isp,_that.countryCode,_that.registeredCountry,_that.asn,_that.riskScore,_that.scamalyticsScore,_that.isProxy,_that.isVpn,_that.isTor,_that.isAbuser,_that.isBlacklisted,_that.isServer,_that.sourceReports);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _IpQuality implements IpQuality {
  const _IpQuality({required this.ip, required this.source, required this.type, this.organization, this.isp, this.countryCode, this.registeredCountry, this.asn, this.riskScore, this.scamalyticsScore, this.isProxy = false, this.isVpn = false, this.isTor = false, this.isAbuser = false, this.isBlacklisted = false, this.isServer = false,  List<IpQualitySourceReport> sourceReports = const []}): _sourceReports = sourceReports;
  factory _IpQuality.fromJson(Map<String, dynamic> json) => _$IpQualityFromJson(json);

@override final  String ip;
@override final  IpQualitySource source;
@override final  IpType type;
@override final  String? organization;
@override final  String? isp;
@override final  String? countryCode;
@override final  String? registeredCountry;
@override final  int? asn;
@override final  int? riskScore;
@override final  int? scamalyticsScore;
@override@JsonKey() final  bool isProxy;
@override@JsonKey() final  bool isVpn;
@override@JsonKey() final  bool isTor;
@override@JsonKey() final  bool isAbuser;
@override@JsonKey() final  bool isBlacklisted;
@override@JsonKey() final  bool isServer;
 final  List<IpQualitySourceReport> _sourceReports;
@override@JsonKey() List<IpQualitySourceReport> get sourceReports {
  if (_sourceReports is EqualUnmodifiableListView) return _sourceReports;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_sourceReports);
}


/// Create a copy of IpQuality
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$IpQualityCopyWith<_IpQuality> get copyWith => __$IpQualityCopyWithImpl<_IpQuality>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$IpQualityToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _IpQuality&&(identical(other.ip, ip) || other.ip == ip)&&(identical(other.source, source) || other.source == source)&&(identical(other.type, type) || other.type == type)&&(identical(other.organization, organization) || other.organization == organization)&&(identical(other.isp, isp) || other.isp == isp)&&(identical(other.countryCode, countryCode) || other.countryCode == countryCode)&&(identical(other.registeredCountry, registeredCountry) || other.registeredCountry == registeredCountry)&&(identical(other.asn, asn) || other.asn == asn)&&(identical(other.riskScore, riskScore) || other.riskScore == riskScore)&&(identical(other.scamalyticsScore, scamalyticsScore) || other.scamalyticsScore == scamalyticsScore)&&(identical(other.isProxy, isProxy) || other.isProxy == isProxy)&&(identical(other.isVpn, isVpn) || other.isVpn == isVpn)&&(identical(other.isTor, isTor) || other.isTor == isTor)&&(identical(other.isAbuser, isAbuser) || other.isAbuser == isAbuser)&&(identical(other.isBlacklisted, isBlacklisted) || other.isBlacklisted == isBlacklisted)&&(identical(other.isServer, isServer) || other.isServer == isServer)&&const DeepCollectionEquality().equals(other.sourceReports, _sourceReports));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,ip,source,type,organization,isp,countryCode,registeredCountry,asn,riskScore,scamalyticsScore,isProxy,isVpn,isTor,isAbuser,isBlacklisted,isServer,const DeepCollectionEquality().hash(_sourceReports));
}

@override
String toString() {
    return 'IpQuality(ip: $ip, source: $source, type: $type, organization: $organization, isp: $isp, countryCode: $countryCode, registeredCountry: $registeredCountry, asn: $asn, riskScore: $riskScore, scamalyticsScore: $scamalyticsScore, isProxy: $isProxy, isVpn: $isVpn, isTor: $isTor, isAbuser: $isAbuser, isBlacklisted: $isBlacklisted, isServer: $isServer, sourceReports: $sourceReports)';
}


}

/// @nodoc
abstract mixin class _$IpQualityCopyWith<$Res> implements $IpQualityCopyWith<$Res> {
  factory _$IpQualityCopyWith(_IpQuality value, $Res Function(_IpQuality) _then) = __$IpQualityCopyWithImpl;
@override @useResult
$Res call({
 String ip, IpQualitySource source, IpType type, String? organization, String? isp, String? countryCode, String? registeredCountry, int? asn, int? riskScore, int? scamalyticsScore, bool isProxy, bool isVpn, bool isTor, bool isAbuser, bool isBlacklisted, bool isServer, List<IpQualitySourceReport> sourceReports
});




}
/// @nodoc
class __$IpQualityCopyWithImpl<$Res>
    implements _$IpQualityCopyWith<$Res> {
  __$IpQualityCopyWithImpl(this._self, this._then);

  final _IpQuality _self;
  final $Res Function(_IpQuality) _then;

/// Create a copy of IpQuality
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? ip = null,Object? source = null,Object? type = null,Object? organization = freezed,Object? isp = freezed,Object? countryCode = freezed,Object? registeredCountry = freezed,Object? asn = freezed,Object? riskScore = freezed,Object? scamalyticsScore = freezed,Object? isProxy = null,Object? isVpn = null,Object? isTor = null,Object? isAbuser = null,Object? isBlacklisted = null,Object? isServer = null,Object? sourceReports = null,}) {
  return _then(_IpQuality(
ip: null == ip ? _self.ip : ip // ignore: cast_nullable_to_non_nullable
as String,source: null == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as IpQualitySource,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as IpType,organization: freezed == organization ? _self.organization : organization // ignore: cast_nullable_to_non_nullable
as String?,isp: freezed == isp ? _self.isp : isp // ignore: cast_nullable_to_non_nullable
as String?,countryCode: freezed == countryCode ? _self.countryCode : countryCode // ignore: cast_nullable_to_non_nullable
as String?,registeredCountry: freezed == registeredCountry ? _self.registeredCountry : registeredCountry // ignore: cast_nullable_to_non_nullable
as String?,asn: freezed == asn ? _self.asn : asn // ignore: cast_nullable_to_non_nullable
as int?,riskScore: freezed == riskScore ? _self.riskScore : riskScore // ignore: cast_nullable_to_non_nullable
as int?,scamalyticsScore: freezed == scamalyticsScore ? _self.scamalyticsScore : scamalyticsScore // ignore: cast_nullable_to_non_nullable
as int?,isProxy: null == isProxy ? _self.isProxy : isProxy // ignore: cast_nullable_to_non_nullable
as bool,isVpn: null == isVpn ? _self.isVpn : isVpn // ignore: cast_nullable_to_non_nullable
as bool,isTor: null == isTor ? _self.isTor : isTor // ignore: cast_nullable_to_non_nullable
as bool,isAbuser: null == isAbuser ? _self.isAbuser : isAbuser // ignore: cast_nullable_to_non_nullable
as bool,isBlacklisted: null == isBlacklisted ? _self.isBlacklisted : isBlacklisted // ignore: cast_nullable_to_non_nullable
as bool,isServer: null == isServer ? _self.isServer : isServer // ignore: cast_nullable_to_non_nullable
as bool,sourceReports: null == sourceReports ? _self._sourceReports : sourceReports // ignore: cast_nullable_to_non_nullable
as List<IpQualitySourceReport>,
  ));
}


}


/// @nodoc
mixin _$ProxyPurity {

 int get profileId; String get proxyName; String? get exitIp; String? get exitCountryCode; IpQuality? get ipQuality; bool get googleReachable; bool get googleSearchBlocked; bool get googleYoutubeBotCheck; String? get googleRegion; bool? get googleGeminiAvailable; bool? get agAvailable; int? get agDelayMs; AiGatewayStatus? get agStatus; int? get agJitterMs; int? get agLossPct; int? get agHandshakeMs; bool? get agH2Ok; bool? get gmAvailable; int? get gmDelayMs; String? get gmRegion; AiGatewayStatus? get gmStatus; int? get gmJitterMs; int? get gmLossPct; bool? get gmApiOk; bool get googleStackSplit; bool? get cxAvailable; int? get cxDelayMs; String? get cxRegion; String? get cxExitIp; AiGatewayStatus? get cxStatus; int? get cxJitterMs; int? get cxLossPct; bool? get cxWsOk; bool get cxWarp; bool get isSlowFiltered; int? get score; String? get error; DateTime get checkedAt;
/// Create a copy of ProxyPurity
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProxyPurityCopyWith<ProxyPurity> get copyWith => _$ProxyPurityCopyWithImpl<ProxyPurity>(this as ProxyPurity, _$identity);

  /// Serializes this ProxyPurity to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ProxyPurity;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ProxyPurity&&(identical(other.profileId, _this.profileId) || other.profileId == _this.profileId)&&(identical(other.proxyName, _this.proxyName) || other.proxyName == _this.proxyName)&&(identical(other.exitIp, _this.exitIp) || other.exitIp == _this.exitIp)&&(identical(other.exitCountryCode, _this.exitCountryCode) || other.exitCountryCode == _this.exitCountryCode)&&(identical(other.ipQuality, _this.ipQuality) || other.ipQuality == _this.ipQuality)&&(identical(other.googleReachable, _this.googleReachable) || other.googleReachable == _this.googleReachable)&&(identical(other.googleSearchBlocked, _this.googleSearchBlocked) || other.googleSearchBlocked == _this.googleSearchBlocked)&&(identical(other.googleYoutubeBotCheck, _this.googleYoutubeBotCheck) || other.googleYoutubeBotCheck == _this.googleYoutubeBotCheck)&&(identical(other.googleRegion, _this.googleRegion) || other.googleRegion == _this.googleRegion)&&(identical(other.googleGeminiAvailable, _this.googleGeminiAvailable) || other.googleGeminiAvailable == _this.googleGeminiAvailable)&&(identical(other.agAvailable, _this.agAvailable) || other.agAvailable == _this.agAvailable)&&(identical(other.agDelayMs, _this.agDelayMs) || other.agDelayMs == _this.agDelayMs)&&(identical(other.agStatus, _this.agStatus) || other.agStatus == _this.agStatus)&&(identical(other.agJitterMs, _this.agJitterMs) || other.agJitterMs == _this.agJitterMs)&&(identical(other.agLossPct, _this.agLossPct) || other.agLossPct == _this.agLossPct)&&(identical(other.agHandshakeMs, _this.agHandshakeMs) || other.agHandshakeMs == _this.agHandshakeMs)&&(identical(other.agH2Ok, _this.agH2Ok) || other.agH2Ok == _this.agH2Ok)&&(identical(other.gmAvailable, _this.gmAvailable) || other.gmAvailable == _this.gmAvailable)&&(identical(other.gmDelayMs, _this.gmDelayMs) || other.gmDelayMs == _this.gmDelayMs)&&(identical(other.gmRegion, _this.gmRegion) || other.gmRegion == _this.gmRegion)&&(identical(other.gmStatus, _this.gmStatus) || other.gmStatus == _this.gmStatus)&&(identical(other.gmJitterMs, _this.gmJitterMs) || other.gmJitterMs == _this.gmJitterMs)&&(identical(other.gmLossPct, _this.gmLossPct) || other.gmLossPct == _this.gmLossPct)&&(identical(other.gmApiOk, _this.gmApiOk) || other.gmApiOk == _this.gmApiOk)&&(identical(other.googleStackSplit, _this.googleStackSplit) || other.googleStackSplit == _this.googleStackSplit)&&(identical(other.cxAvailable, _this.cxAvailable) || other.cxAvailable == _this.cxAvailable)&&(identical(other.cxDelayMs, _this.cxDelayMs) || other.cxDelayMs == _this.cxDelayMs)&&(identical(other.cxRegion, _this.cxRegion) || other.cxRegion == _this.cxRegion)&&(identical(other.cxExitIp, _this.cxExitIp) || other.cxExitIp == _this.cxExitIp)&&(identical(other.cxStatus, _this.cxStatus) || other.cxStatus == _this.cxStatus)&&(identical(other.cxJitterMs, _this.cxJitterMs) || other.cxJitterMs == _this.cxJitterMs)&&(identical(other.cxLossPct, _this.cxLossPct) || other.cxLossPct == _this.cxLossPct)&&(identical(other.cxWsOk, _this.cxWsOk) || other.cxWsOk == _this.cxWsOk)&&(identical(other.cxWarp, _this.cxWarp) || other.cxWarp == _this.cxWarp)&&(identical(other.isSlowFiltered, _this.isSlowFiltered) || other.isSlowFiltered == _this.isSlowFiltered)&&(identical(other.score, _this.score) || other.score == _this.score)&&(identical(other.error, _this.error) || other.error == _this.error)&&(identical(other.checkedAt, _this.checkedAt) || other.checkedAt == _this.checkedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ProxyPurity;
  return Object.hashAll([runtimeType,_this.profileId,_this.proxyName,_this.exitIp,_this.exitCountryCode,_this.ipQuality,_this.googleReachable,_this.googleSearchBlocked,_this.googleYoutubeBotCheck,_this.googleRegion,_this.googleGeminiAvailable,_this.agAvailable,_this.agDelayMs,_this.agStatus,_this.agJitterMs,_this.agLossPct,_this.agHandshakeMs,_this.agH2Ok,_this.gmAvailable,_this.gmDelayMs,_this.gmRegion,_this.gmStatus,_this.gmJitterMs,_this.gmLossPct,_this.gmApiOk,_this.googleStackSplit,_this.cxAvailable,_this.cxDelayMs,_this.cxRegion,_this.cxExitIp,_this.cxStatus,_this.cxJitterMs,_this.cxLossPct,_this.cxWsOk,_this.cxWarp,_this.isSlowFiltered,_this.score,_this.error,_this.checkedAt]);
}

@override
String toString() {
  final _this = this as ProxyPurity;
  return 'ProxyPurity(profileId: ${_this.profileId}, proxyName: ${_this.proxyName}, exitIp: ${_this.exitIp}, exitCountryCode: ${_this.exitCountryCode}, ipQuality: ${_this.ipQuality}, googleReachable: ${_this.googleReachable}, googleSearchBlocked: ${_this.googleSearchBlocked}, googleYoutubeBotCheck: ${_this.googleYoutubeBotCheck}, googleRegion: ${_this.googleRegion}, googleGeminiAvailable: ${_this.googleGeminiAvailable}, agAvailable: ${_this.agAvailable}, agDelayMs: ${_this.agDelayMs}, agStatus: ${_this.agStatus}, agJitterMs: ${_this.agJitterMs}, agLossPct: ${_this.agLossPct}, agHandshakeMs: ${_this.agHandshakeMs}, agH2Ok: ${_this.agH2Ok}, gmAvailable: ${_this.gmAvailable}, gmDelayMs: ${_this.gmDelayMs}, gmRegion: ${_this.gmRegion}, gmStatus: ${_this.gmStatus}, gmJitterMs: ${_this.gmJitterMs}, gmLossPct: ${_this.gmLossPct}, gmApiOk: ${_this.gmApiOk}, googleStackSplit: ${_this.googleStackSplit}, cxAvailable: ${_this.cxAvailable}, cxDelayMs: ${_this.cxDelayMs}, cxRegion: ${_this.cxRegion}, cxExitIp: ${_this.cxExitIp}, cxStatus: ${_this.cxStatus}, cxJitterMs: ${_this.cxJitterMs}, cxLossPct: ${_this.cxLossPct}, cxWsOk: ${_this.cxWsOk}, cxWarp: ${_this.cxWarp}, isSlowFiltered: ${_this.isSlowFiltered}, score: ${_this.score}, error: ${_this.error}, checkedAt: ${_this.checkedAt})';
}


}

/// @nodoc
abstract mixin class $ProxyPurityCopyWith<$Res>  {
  factory $ProxyPurityCopyWith(ProxyPurity value, $Res Function(ProxyPurity) _then) = _$ProxyPurityCopyWithImpl;
@useResult
$Res call({
 int profileId, String proxyName, String? exitIp, String? exitCountryCode, IpQuality? ipQuality, bool googleReachable, bool googleSearchBlocked, bool googleYoutubeBotCheck, String? googleRegion, bool? googleGeminiAvailable, bool? agAvailable, int? agDelayMs, AiGatewayStatus? agStatus, int? agJitterMs, int? agLossPct, int? agHandshakeMs, bool? agH2Ok, bool? gmAvailable, int? gmDelayMs, String? gmRegion, AiGatewayStatus? gmStatus, int? gmJitterMs, int? gmLossPct, bool? gmApiOk, bool googleStackSplit, bool? cxAvailable, int? cxDelayMs, String? cxRegion, String? cxExitIp, AiGatewayStatus? cxStatus, int? cxJitterMs, int? cxLossPct, bool? cxWsOk, bool cxWarp, bool isSlowFiltered, int? score, String? error, DateTime checkedAt
});


$IpQualityCopyWith<$Res>? get ipQuality;

}
/// @nodoc
class _$ProxyPurityCopyWithImpl<$Res>
    implements $ProxyPurityCopyWith<$Res> {
  _$ProxyPurityCopyWithImpl(this._self, this._then);

  final ProxyPurity _self;
  final $Res Function(ProxyPurity) _then;

/// Create a copy of ProxyPurity
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? profileId = null,Object? proxyName = null,Object? exitIp = freezed,Object? exitCountryCode = freezed,Object? ipQuality = freezed,Object? googleReachable = null,Object? googleSearchBlocked = null,Object? googleYoutubeBotCheck = null,Object? googleRegion = freezed,Object? googleGeminiAvailable = freezed,Object? agAvailable = freezed,Object? agDelayMs = freezed,Object? agStatus = freezed,Object? agJitterMs = freezed,Object? agLossPct = freezed,Object? agHandshakeMs = freezed,Object? agH2Ok = freezed,Object? gmAvailable = freezed,Object? gmDelayMs = freezed,Object? gmRegion = freezed,Object? gmStatus = freezed,Object? gmJitterMs = freezed,Object? gmLossPct = freezed,Object? gmApiOk = freezed,Object? googleStackSplit = null,Object? cxAvailable = freezed,Object? cxDelayMs = freezed,Object? cxRegion = freezed,Object? cxExitIp = freezed,Object? cxStatus = freezed,Object? cxJitterMs = freezed,Object? cxLossPct = freezed,Object? cxWsOk = freezed,Object? cxWarp = null,Object? isSlowFiltered = null,Object? score = freezed,Object? error = freezed,Object? checkedAt = null,}) {
  return _then(ProxyPurity(
profileId: null == profileId ? _self.profileId : profileId // ignore: cast_nullable_to_non_nullable
as int,proxyName: null == proxyName ? _self.proxyName : proxyName // ignore: cast_nullable_to_non_nullable
as String,exitIp: freezed == exitIp ? _self.exitIp : exitIp // ignore: cast_nullable_to_non_nullable
as String?,exitCountryCode: freezed == exitCountryCode ? _self.exitCountryCode : exitCountryCode // ignore: cast_nullable_to_non_nullable
as String?,ipQuality: freezed == ipQuality ? _self.ipQuality : ipQuality // ignore: cast_nullable_to_non_nullable
as IpQuality?,googleReachable: null == googleReachable ? _self.googleReachable : googleReachable // ignore: cast_nullable_to_non_nullable
as bool,googleSearchBlocked: null == googleSearchBlocked ? _self.googleSearchBlocked : googleSearchBlocked // ignore: cast_nullable_to_non_nullable
as bool,googleYoutubeBotCheck: null == googleYoutubeBotCheck ? _self.googleYoutubeBotCheck : googleYoutubeBotCheck // ignore: cast_nullable_to_non_nullable
as bool,googleRegion: freezed == googleRegion ? _self.googleRegion : googleRegion // ignore: cast_nullable_to_non_nullable
as String?,googleGeminiAvailable: freezed == googleGeminiAvailable ? _self.googleGeminiAvailable : googleGeminiAvailable // ignore: cast_nullable_to_non_nullable
as bool?,agAvailable: freezed == agAvailable ? _self.agAvailable : agAvailable // ignore: cast_nullable_to_non_nullable
as bool?,agDelayMs: freezed == agDelayMs ? _self.agDelayMs : agDelayMs // ignore: cast_nullable_to_non_nullable
as int?,agStatus: freezed == agStatus ? _self.agStatus : agStatus // ignore: cast_nullable_to_non_nullable
as AiGatewayStatus?,agJitterMs: freezed == agJitterMs ? _self.agJitterMs : agJitterMs // ignore: cast_nullable_to_non_nullable
as int?,agLossPct: freezed == agLossPct ? _self.agLossPct : agLossPct // ignore: cast_nullable_to_non_nullable
as int?,agHandshakeMs: freezed == agHandshakeMs ? _self.agHandshakeMs : agHandshakeMs // ignore: cast_nullable_to_non_nullable
as int?,agH2Ok: freezed == agH2Ok ? _self.agH2Ok : agH2Ok // ignore: cast_nullable_to_non_nullable
as bool?,gmAvailable: freezed == gmAvailable ? _self.gmAvailable : gmAvailable // ignore: cast_nullable_to_non_nullable
as bool?,gmDelayMs: freezed == gmDelayMs ? _self.gmDelayMs : gmDelayMs // ignore: cast_nullable_to_non_nullable
as int?,gmRegion: freezed == gmRegion ? _self.gmRegion : gmRegion // ignore: cast_nullable_to_non_nullable
as String?,gmStatus: freezed == gmStatus ? _self.gmStatus : gmStatus // ignore: cast_nullable_to_non_nullable
as AiGatewayStatus?,gmJitterMs: freezed == gmJitterMs ? _self.gmJitterMs : gmJitterMs // ignore: cast_nullable_to_non_nullable
as int?,gmLossPct: freezed == gmLossPct ? _self.gmLossPct : gmLossPct // ignore: cast_nullable_to_non_nullable
as int?,gmApiOk: freezed == gmApiOk ? _self.gmApiOk : gmApiOk // ignore: cast_nullable_to_non_nullable
as bool?,googleStackSplit: null == googleStackSplit ? _self.googleStackSplit : googleStackSplit // ignore: cast_nullable_to_non_nullable
as bool,cxAvailable: freezed == cxAvailable ? _self.cxAvailable : cxAvailable // ignore: cast_nullable_to_non_nullable
as bool?,cxDelayMs: freezed == cxDelayMs ? _self.cxDelayMs : cxDelayMs // ignore: cast_nullable_to_non_nullable
as int?,cxRegion: freezed == cxRegion ? _self.cxRegion : cxRegion // ignore: cast_nullable_to_non_nullable
as String?,cxExitIp: freezed == cxExitIp ? _self.cxExitIp : cxExitIp // ignore: cast_nullable_to_non_nullable
as String?,cxStatus: freezed == cxStatus ? _self.cxStatus : cxStatus // ignore: cast_nullable_to_non_nullable
as AiGatewayStatus?,cxJitterMs: freezed == cxJitterMs ? _self.cxJitterMs : cxJitterMs // ignore: cast_nullable_to_non_nullable
as int?,cxLossPct: freezed == cxLossPct ? _self.cxLossPct : cxLossPct // ignore: cast_nullable_to_non_nullable
as int?,cxWsOk: freezed == cxWsOk ? _self.cxWsOk : cxWsOk // ignore: cast_nullable_to_non_nullable
as bool?,cxWarp: null == cxWarp ? _self.cxWarp : cxWarp // ignore: cast_nullable_to_non_nullable
as bool,isSlowFiltered: null == isSlowFiltered ? _self.isSlowFiltered : isSlowFiltered // ignore: cast_nullable_to_non_nullable
as bool,score: freezed == score ? _self.score : score // ignore: cast_nullable_to_non_nullable
as int?,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as String?,checkedAt: null == checkedAt ? _self.checkedAt : checkedAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}
/// Create a copy of ProxyPurity
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$IpQualityCopyWith<$Res>? get ipQuality {
    if (_self.ipQuality == null) {
    return null;
  }

  return $IpQualityCopyWith<$Res>(_self.ipQuality!, (value) {
    return _then(_self.copyWith(ipQuality: value));
  });
}
}


/// Adds pattern-matching-related methods to [ProxyPurity].
extension ProxyPurityPatterns on ProxyPurity {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ProxyPurity value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ProxyPurity() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ProxyPurity value)  $default,){
final _that = this;
switch (_that) {
case _ProxyPurity():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ProxyPurity value)?  $default,){
final _that = this;
switch (_that) {
case _ProxyPurity() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int profileId,  String proxyName,  String? exitIp,  String? exitCountryCode,  IpQuality? ipQuality,  bool googleReachable,  bool googleSearchBlocked,  bool googleYoutubeBotCheck,  String? googleRegion,  bool? googleGeminiAvailable,  bool? agAvailable,  int? agDelayMs,  AiGatewayStatus? agStatus,  int? agJitterMs,  int? agLossPct,  int? agHandshakeMs,  bool? agH2Ok,  bool? gmAvailable,  int? gmDelayMs,  String? gmRegion,  AiGatewayStatus? gmStatus,  int? gmJitterMs,  int? gmLossPct,  bool? gmApiOk,  bool googleStackSplit,  bool? cxAvailable,  int? cxDelayMs,  String? cxRegion,  String? cxExitIp,  AiGatewayStatus? cxStatus,  int? cxJitterMs,  int? cxLossPct,  bool? cxWsOk,  bool cxWarp,  bool isSlowFiltered,  int? score,  String? error,  DateTime checkedAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ProxyPurity() when $default != null:
return $default(_that.profileId,_that.proxyName,_that.exitIp,_that.exitCountryCode,_that.ipQuality,_that.googleReachable,_that.googleSearchBlocked,_that.googleYoutubeBotCheck,_that.googleRegion,_that.googleGeminiAvailable,_that.agAvailable,_that.agDelayMs,_that.agStatus,_that.agJitterMs,_that.agLossPct,_that.agHandshakeMs,_that.agH2Ok,_that.gmAvailable,_that.gmDelayMs,_that.gmRegion,_that.gmStatus,_that.gmJitterMs,_that.gmLossPct,_that.gmApiOk,_that.googleStackSplit,_that.cxAvailable,_that.cxDelayMs,_that.cxRegion,_that.cxExitIp,_that.cxStatus,_that.cxJitterMs,_that.cxLossPct,_that.cxWsOk,_that.cxWarp,_that.isSlowFiltered,_that.score,_that.error,_that.checkedAt);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int profileId,  String proxyName,  String? exitIp,  String? exitCountryCode,  IpQuality? ipQuality,  bool googleReachable,  bool googleSearchBlocked,  bool googleYoutubeBotCheck,  String? googleRegion,  bool? googleGeminiAvailable,  bool? agAvailable,  int? agDelayMs,  AiGatewayStatus? agStatus,  int? agJitterMs,  int? agLossPct,  int? agHandshakeMs,  bool? agH2Ok,  bool? gmAvailable,  int? gmDelayMs,  String? gmRegion,  AiGatewayStatus? gmStatus,  int? gmJitterMs,  int? gmLossPct,  bool? gmApiOk,  bool googleStackSplit,  bool? cxAvailable,  int? cxDelayMs,  String? cxRegion,  String? cxExitIp,  AiGatewayStatus? cxStatus,  int? cxJitterMs,  int? cxLossPct,  bool? cxWsOk,  bool cxWarp,  bool isSlowFiltered,  int? score,  String? error,  DateTime checkedAt)  $default,) {final _that = this;
switch (_that) {
case _ProxyPurity():
return $default(_that.profileId,_that.proxyName,_that.exitIp,_that.exitCountryCode,_that.ipQuality,_that.googleReachable,_that.googleSearchBlocked,_that.googleYoutubeBotCheck,_that.googleRegion,_that.googleGeminiAvailable,_that.agAvailable,_that.agDelayMs,_that.agStatus,_that.agJitterMs,_that.agLossPct,_that.agHandshakeMs,_that.agH2Ok,_that.gmAvailable,_that.gmDelayMs,_that.gmRegion,_that.gmStatus,_that.gmJitterMs,_that.gmLossPct,_that.gmApiOk,_that.googleStackSplit,_that.cxAvailable,_that.cxDelayMs,_that.cxRegion,_that.cxExitIp,_that.cxStatus,_that.cxJitterMs,_that.cxLossPct,_that.cxWsOk,_that.cxWarp,_that.isSlowFiltered,_that.score,_that.error,_that.checkedAt);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int profileId,  String proxyName,  String? exitIp,  String? exitCountryCode,  IpQuality? ipQuality,  bool googleReachable,  bool googleSearchBlocked,  bool googleYoutubeBotCheck,  String? googleRegion,  bool? googleGeminiAvailable,  bool? agAvailable,  int? agDelayMs,  AiGatewayStatus? agStatus,  int? agJitterMs,  int? agLossPct,  int? agHandshakeMs,  bool? agH2Ok,  bool? gmAvailable,  int? gmDelayMs,  String? gmRegion,  AiGatewayStatus? gmStatus,  int? gmJitterMs,  int? gmLossPct,  bool? gmApiOk,  bool googleStackSplit,  bool? cxAvailable,  int? cxDelayMs,  String? cxRegion,  String? cxExitIp,  AiGatewayStatus? cxStatus,  int? cxJitterMs,  int? cxLossPct,  bool? cxWsOk,  bool cxWarp,  bool isSlowFiltered,  int? score,  String? error,  DateTime checkedAt)?  $default,) {final _that = this;
switch (_that) {
case _ProxyPurity() when $default != null:
return $default(_that.profileId,_that.proxyName,_that.exitIp,_that.exitCountryCode,_that.ipQuality,_that.googleReachable,_that.googleSearchBlocked,_that.googleYoutubeBotCheck,_that.googleRegion,_that.googleGeminiAvailable,_that.agAvailable,_that.agDelayMs,_that.agStatus,_that.agJitterMs,_that.agLossPct,_that.agHandshakeMs,_that.agH2Ok,_that.gmAvailable,_that.gmDelayMs,_that.gmRegion,_that.gmStatus,_that.gmJitterMs,_that.gmLossPct,_that.gmApiOk,_that.googleStackSplit,_that.cxAvailable,_that.cxDelayMs,_that.cxRegion,_that.cxExitIp,_that.cxStatus,_that.cxJitterMs,_that.cxLossPct,_that.cxWsOk,_that.cxWarp,_that.isSlowFiltered,_that.score,_that.error,_that.checkedAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ProxyPurity implements ProxyPurity {
  const _ProxyPurity({this.profileId = 0, required this.proxyName, this.exitIp, this.exitCountryCode, this.ipQuality, this.googleReachable = false, this.googleSearchBlocked = false, this.googleYoutubeBotCheck = false, this.googleRegion, this.googleGeminiAvailable, this.agAvailable, this.agDelayMs, this.agStatus, this.agJitterMs, this.agLossPct, this.agHandshakeMs, this.agH2Ok, this.gmAvailable, this.gmDelayMs, this.gmRegion, this.gmStatus, this.gmJitterMs, this.gmLossPct, this.gmApiOk, this.googleStackSplit = false, this.cxAvailable, this.cxDelayMs, this.cxRegion, this.cxExitIp, this.cxStatus, this.cxJitterMs, this.cxLossPct, this.cxWsOk, this.cxWarp = false, this.isSlowFiltered = false, this.score, this.error, required this.checkedAt});
  factory _ProxyPurity.fromJson(Map<String, dynamic> json) => _$ProxyPurityFromJson(json);

@override@JsonKey() final  int profileId;
@override final  String proxyName;
@override final  String? exitIp;
@override final  String? exitCountryCode;
@override final  IpQuality? ipQuality;
@override@JsonKey() final  bool googleReachable;
@override@JsonKey() final  bool googleSearchBlocked;
@override@JsonKey() final  bool googleYoutubeBotCheck;
@override final  String? googleRegion;
@override final  bool? googleGeminiAvailable;
@override final  bool? agAvailable;
@override final  int? agDelayMs;
@override final  AiGatewayStatus? agStatus;
@override final  int? agJitterMs;
@override final  int? agLossPct;
@override final  int? agHandshakeMs;
@override final  bool? agH2Ok;
@override final  bool? gmAvailable;
@override final  int? gmDelayMs;
@override final  String? gmRegion;
@override final  AiGatewayStatus? gmStatus;
@override final  int? gmJitterMs;
@override final  int? gmLossPct;
@override final  bool? gmApiOk;
@override@JsonKey() final  bool googleStackSplit;
@override final  bool? cxAvailable;
@override final  int? cxDelayMs;
@override final  String? cxRegion;
@override final  String? cxExitIp;
@override final  AiGatewayStatus? cxStatus;
@override final  int? cxJitterMs;
@override final  int? cxLossPct;
@override final  bool? cxWsOk;
@override@JsonKey() final  bool cxWarp;
@override@JsonKey() final  bool isSlowFiltered;
@override final  int? score;
@override final  String? error;
@override final  DateTime checkedAt;

/// Create a copy of ProxyPurity
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ProxyPurityCopyWith<_ProxyPurity> get copyWith => __$ProxyPurityCopyWithImpl<_ProxyPurity>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ProxyPurityToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ProxyPurity&&(identical(other.profileId, profileId) || other.profileId == profileId)&&(identical(other.proxyName, proxyName) || other.proxyName == proxyName)&&(identical(other.exitIp, exitIp) || other.exitIp == exitIp)&&(identical(other.exitCountryCode, exitCountryCode) || other.exitCountryCode == exitCountryCode)&&(identical(other.ipQuality, ipQuality) || other.ipQuality == ipQuality)&&(identical(other.googleReachable, googleReachable) || other.googleReachable == googleReachable)&&(identical(other.googleSearchBlocked, googleSearchBlocked) || other.googleSearchBlocked == googleSearchBlocked)&&(identical(other.googleYoutubeBotCheck, googleYoutubeBotCheck) || other.googleYoutubeBotCheck == googleYoutubeBotCheck)&&(identical(other.googleRegion, googleRegion) || other.googleRegion == googleRegion)&&(identical(other.googleGeminiAvailable, googleGeminiAvailable) || other.googleGeminiAvailable == googleGeminiAvailable)&&(identical(other.agAvailable, agAvailable) || other.agAvailable == agAvailable)&&(identical(other.agDelayMs, agDelayMs) || other.agDelayMs == agDelayMs)&&(identical(other.agStatus, agStatus) || other.agStatus == agStatus)&&(identical(other.agJitterMs, agJitterMs) || other.agJitterMs == agJitterMs)&&(identical(other.agLossPct, agLossPct) || other.agLossPct == agLossPct)&&(identical(other.agHandshakeMs, agHandshakeMs) || other.agHandshakeMs == agHandshakeMs)&&(identical(other.agH2Ok, agH2Ok) || other.agH2Ok == agH2Ok)&&(identical(other.gmAvailable, gmAvailable) || other.gmAvailable == gmAvailable)&&(identical(other.gmDelayMs, gmDelayMs) || other.gmDelayMs == gmDelayMs)&&(identical(other.gmRegion, gmRegion) || other.gmRegion == gmRegion)&&(identical(other.gmStatus, gmStatus) || other.gmStatus == gmStatus)&&(identical(other.gmJitterMs, gmJitterMs) || other.gmJitterMs == gmJitterMs)&&(identical(other.gmLossPct, gmLossPct) || other.gmLossPct == gmLossPct)&&(identical(other.gmApiOk, gmApiOk) || other.gmApiOk == gmApiOk)&&(identical(other.googleStackSplit, googleStackSplit) || other.googleStackSplit == googleStackSplit)&&(identical(other.cxAvailable, cxAvailable) || other.cxAvailable == cxAvailable)&&(identical(other.cxDelayMs, cxDelayMs) || other.cxDelayMs == cxDelayMs)&&(identical(other.cxRegion, cxRegion) || other.cxRegion == cxRegion)&&(identical(other.cxExitIp, cxExitIp) || other.cxExitIp == cxExitIp)&&(identical(other.cxStatus, cxStatus) || other.cxStatus == cxStatus)&&(identical(other.cxJitterMs, cxJitterMs) || other.cxJitterMs == cxJitterMs)&&(identical(other.cxLossPct, cxLossPct) || other.cxLossPct == cxLossPct)&&(identical(other.cxWsOk, cxWsOk) || other.cxWsOk == cxWsOk)&&(identical(other.cxWarp, cxWarp) || other.cxWarp == cxWarp)&&(identical(other.isSlowFiltered, isSlowFiltered) || other.isSlowFiltered == isSlowFiltered)&&(identical(other.score, score) || other.score == score)&&(identical(other.error, error) || other.error == error)&&(identical(other.checkedAt, checkedAt) || other.checkedAt == checkedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hashAll([runtimeType,profileId,proxyName,exitIp,exitCountryCode,ipQuality,googleReachable,googleSearchBlocked,googleYoutubeBotCheck,googleRegion,googleGeminiAvailable,agAvailable,agDelayMs,agStatus,agJitterMs,agLossPct,agHandshakeMs,agH2Ok,gmAvailable,gmDelayMs,gmRegion,gmStatus,gmJitterMs,gmLossPct,gmApiOk,googleStackSplit,cxAvailable,cxDelayMs,cxRegion,cxExitIp,cxStatus,cxJitterMs,cxLossPct,cxWsOk,cxWarp,isSlowFiltered,score,error,checkedAt]);
}

@override
String toString() {
    return 'ProxyPurity(profileId: $profileId, proxyName: $proxyName, exitIp: $exitIp, exitCountryCode: $exitCountryCode, ipQuality: $ipQuality, googleReachable: $googleReachable, googleSearchBlocked: $googleSearchBlocked, googleYoutubeBotCheck: $googleYoutubeBotCheck, googleRegion: $googleRegion, googleGeminiAvailable: $googleGeminiAvailable, agAvailable: $agAvailable, agDelayMs: $agDelayMs, agStatus: $agStatus, agJitterMs: $agJitterMs, agLossPct: $agLossPct, agHandshakeMs: $agHandshakeMs, agH2Ok: $agH2Ok, gmAvailable: $gmAvailable, gmDelayMs: $gmDelayMs, gmRegion: $gmRegion, gmStatus: $gmStatus, gmJitterMs: $gmJitterMs, gmLossPct: $gmLossPct, gmApiOk: $gmApiOk, googleStackSplit: $googleStackSplit, cxAvailable: $cxAvailable, cxDelayMs: $cxDelayMs, cxRegion: $cxRegion, cxExitIp: $cxExitIp, cxStatus: $cxStatus, cxJitterMs: $cxJitterMs, cxLossPct: $cxLossPct, cxWsOk: $cxWsOk, cxWarp: $cxWarp, isSlowFiltered: $isSlowFiltered, score: $score, error: $error, checkedAt: $checkedAt)';
}


}

/// @nodoc
abstract mixin class _$ProxyPurityCopyWith<$Res> implements $ProxyPurityCopyWith<$Res> {
  factory _$ProxyPurityCopyWith(_ProxyPurity value, $Res Function(_ProxyPurity) _then) = __$ProxyPurityCopyWithImpl;
@override @useResult
$Res call({
 int profileId, String proxyName, String? exitIp, String? exitCountryCode, IpQuality? ipQuality, bool googleReachable, bool googleSearchBlocked, bool googleYoutubeBotCheck, String? googleRegion, bool? googleGeminiAvailable, bool? agAvailable, int? agDelayMs, AiGatewayStatus? agStatus, int? agJitterMs, int? agLossPct, int? agHandshakeMs, bool? agH2Ok, bool? gmAvailable, int? gmDelayMs, String? gmRegion, AiGatewayStatus? gmStatus, int? gmJitterMs, int? gmLossPct, bool? gmApiOk, bool googleStackSplit, bool? cxAvailable, int? cxDelayMs, String? cxRegion, String? cxExitIp, AiGatewayStatus? cxStatus, int? cxJitterMs, int? cxLossPct, bool? cxWsOk, bool cxWarp, bool isSlowFiltered, int? score, String? error, DateTime checkedAt
});


@override $IpQualityCopyWith<$Res>? get ipQuality;

}
/// @nodoc
class __$ProxyPurityCopyWithImpl<$Res>
    implements _$ProxyPurityCopyWith<$Res> {
  __$ProxyPurityCopyWithImpl(this._self, this._then);

  final _ProxyPurity _self;
  final $Res Function(_ProxyPurity) _then;

/// Create a copy of ProxyPurity
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? profileId = null,Object? proxyName = null,Object? exitIp = freezed,Object? exitCountryCode = freezed,Object? ipQuality = freezed,Object? googleReachable = null,Object? googleSearchBlocked = null,Object? googleYoutubeBotCheck = null,Object? googleRegion = freezed,Object? googleGeminiAvailable = freezed,Object? agAvailable = freezed,Object? agDelayMs = freezed,Object? agStatus = freezed,Object? agJitterMs = freezed,Object? agLossPct = freezed,Object? agHandshakeMs = freezed,Object? agH2Ok = freezed,Object? gmAvailable = freezed,Object? gmDelayMs = freezed,Object? gmRegion = freezed,Object? gmStatus = freezed,Object? gmJitterMs = freezed,Object? gmLossPct = freezed,Object? gmApiOk = freezed,Object? googleStackSplit = null,Object? cxAvailable = freezed,Object? cxDelayMs = freezed,Object? cxRegion = freezed,Object? cxExitIp = freezed,Object? cxStatus = freezed,Object? cxJitterMs = freezed,Object? cxLossPct = freezed,Object? cxWsOk = freezed,Object? cxWarp = null,Object? isSlowFiltered = null,Object? score = freezed,Object? error = freezed,Object? checkedAt = null,}) {
  return _then(_ProxyPurity(
profileId: null == profileId ? _self.profileId : profileId // ignore: cast_nullable_to_non_nullable
as int,proxyName: null == proxyName ? _self.proxyName : proxyName // ignore: cast_nullable_to_non_nullable
as String,exitIp: freezed == exitIp ? _self.exitIp : exitIp // ignore: cast_nullable_to_non_nullable
as String?,exitCountryCode: freezed == exitCountryCode ? _self.exitCountryCode : exitCountryCode // ignore: cast_nullable_to_non_nullable
as String?,ipQuality: freezed == ipQuality ? _self.ipQuality : ipQuality // ignore: cast_nullable_to_non_nullable
as IpQuality?,googleReachable: null == googleReachable ? _self.googleReachable : googleReachable // ignore: cast_nullable_to_non_nullable
as bool,googleSearchBlocked: null == googleSearchBlocked ? _self.googleSearchBlocked : googleSearchBlocked // ignore: cast_nullable_to_non_nullable
as bool,googleYoutubeBotCheck: null == googleYoutubeBotCheck ? _self.googleYoutubeBotCheck : googleYoutubeBotCheck // ignore: cast_nullable_to_non_nullable
as bool,googleRegion: freezed == googleRegion ? _self.googleRegion : googleRegion // ignore: cast_nullable_to_non_nullable
as String?,googleGeminiAvailable: freezed == googleGeminiAvailable ? _self.googleGeminiAvailable : googleGeminiAvailable // ignore: cast_nullable_to_non_nullable
as bool?,agAvailable: freezed == agAvailable ? _self.agAvailable : agAvailable // ignore: cast_nullable_to_non_nullable
as bool?,agDelayMs: freezed == agDelayMs ? _self.agDelayMs : agDelayMs // ignore: cast_nullable_to_non_nullable
as int?,agStatus: freezed == agStatus ? _self.agStatus : agStatus // ignore: cast_nullable_to_non_nullable
as AiGatewayStatus?,agJitterMs: freezed == agJitterMs ? _self.agJitterMs : agJitterMs // ignore: cast_nullable_to_non_nullable
as int?,agLossPct: freezed == agLossPct ? _self.agLossPct : agLossPct // ignore: cast_nullable_to_non_nullable
as int?,agHandshakeMs: freezed == agHandshakeMs ? _self.agHandshakeMs : agHandshakeMs // ignore: cast_nullable_to_non_nullable
as int?,agH2Ok: freezed == agH2Ok ? _self.agH2Ok : agH2Ok // ignore: cast_nullable_to_non_nullable
as bool?,gmAvailable: freezed == gmAvailable ? _self.gmAvailable : gmAvailable // ignore: cast_nullable_to_non_nullable
as bool?,gmDelayMs: freezed == gmDelayMs ? _self.gmDelayMs : gmDelayMs // ignore: cast_nullable_to_non_nullable
as int?,gmRegion: freezed == gmRegion ? _self.gmRegion : gmRegion // ignore: cast_nullable_to_non_nullable
as String?,gmStatus: freezed == gmStatus ? _self.gmStatus : gmStatus // ignore: cast_nullable_to_non_nullable
as AiGatewayStatus?,gmJitterMs: freezed == gmJitterMs ? _self.gmJitterMs : gmJitterMs // ignore: cast_nullable_to_non_nullable
as int?,gmLossPct: freezed == gmLossPct ? _self.gmLossPct : gmLossPct // ignore: cast_nullable_to_non_nullable
as int?,gmApiOk: freezed == gmApiOk ? _self.gmApiOk : gmApiOk // ignore: cast_nullable_to_non_nullable
as bool?,googleStackSplit: null == googleStackSplit ? _self.googleStackSplit : googleStackSplit // ignore: cast_nullable_to_non_nullable
as bool,cxAvailable: freezed == cxAvailable ? _self.cxAvailable : cxAvailable // ignore: cast_nullable_to_non_nullable
as bool?,cxDelayMs: freezed == cxDelayMs ? _self.cxDelayMs : cxDelayMs // ignore: cast_nullable_to_non_nullable
as int?,cxRegion: freezed == cxRegion ? _self.cxRegion : cxRegion // ignore: cast_nullable_to_non_nullable
as String?,cxExitIp: freezed == cxExitIp ? _self.cxExitIp : cxExitIp // ignore: cast_nullable_to_non_nullable
as String?,cxStatus: freezed == cxStatus ? _self.cxStatus : cxStatus // ignore: cast_nullable_to_non_nullable
as AiGatewayStatus?,cxJitterMs: freezed == cxJitterMs ? _self.cxJitterMs : cxJitterMs // ignore: cast_nullable_to_non_nullable
as int?,cxLossPct: freezed == cxLossPct ? _self.cxLossPct : cxLossPct // ignore: cast_nullable_to_non_nullable
as int?,cxWsOk: freezed == cxWsOk ? _self.cxWsOk : cxWsOk // ignore: cast_nullable_to_non_nullable
as bool?,cxWarp: null == cxWarp ? _self.cxWarp : cxWarp // ignore: cast_nullable_to_non_nullable
as bool,isSlowFiltered: null == isSlowFiltered ? _self.isSlowFiltered : isSlowFiltered // ignore: cast_nullable_to_non_nullable
as bool,score: freezed == score ? _self.score : score // ignore: cast_nullable_to_non_nullable
as int?,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as String?,checkedAt: null == checkedAt ? _self.checkedAt : checkedAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}

/// Create a copy of ProxyPurity
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$IpQualityCopyWith<$Res>? get ipQuality {
    if (_self.ipQuality == null) {
    return null;
  }

  return $IpQualityCopyWith<$Res>(_self.ipQuality!, (value) {
    return _then(_self.copyWith(ipQuality: value));
  });
}
}

// dart format on
