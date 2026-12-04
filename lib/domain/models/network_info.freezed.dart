// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'network_info.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$NetworkInfo {

 String? get wifiIp; String? get cellularIp; String? get hotspotIp; String? get hotspotSubnet; bool get isHotspotActive;
/// Create a copy of NetworkInfo
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$NetworkInfoCopyWith<NetworkInfo> get copyWith => _$NetworkInfoCopyWithImpl<NetworkInfo>(this as NetworkInfo, _$identity);

  /// Serializes this NetworkInfo to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is NetworkInfo&&(identical(other.wifiIp, wifiIp) || other.wifiIp == wifiIp)&&(identical(other.cellularIp, cellularIp) || other.cellularIp == cellularIp)&&(identical(other.hotspotIp, hotspotIp) || other.hotspotIp == hotspotIp)&&(identical(other.hotspotSubnet, hotspotSubnet) || other.hotspotSubnet == hotspotSubnet)&&(identical(other.isHotspotActive, isHotspotActive) || other.isHotspotActive == isHotspotActive));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,wifiIp,cellularIp,hotspotIp,hotspotSubnet,isHotspotActive);

@override
String toString() {
  return 'NetworkInfo(wifiIp: $wifiIp, cellularIp: $cellularIp, hotspotIp: $hotspotIp, hotspotSubnet: $hotspotSubnet, isHotspotActive: $isHotspotActive)';
}


}

/// @nodoc
abstract mixin class $NetworkInfoCopyWith<$Res>  {
  factory $NetworkInfoCopyWith(NetworkInfo value, $Res Function(NetworkInfo) _then) = _$NetworkInfoCopyWithImpl;
@useResult
$Res call({
 String? wifiIp, String? cellularIp, String? hotspotIp, String? hotspotSubnet, bool isHotspotActive
});




}
/// @nodoc
class _$NetworkInfoCopyWithImpl<$Res>
    implements $NetworkInfoCopyWith<$Res> {
  _$NetworkInfoCopyWithImpl(this._self, this._then);

  final NetworkInfo _self;
  final $Res Function(NetworkInfo) _then;

/// Create a copy of NetworkInfo
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? wifiIp = freezed,Object? cellularIp = freezed,Object? hotspotIp = freezed,Object? hotspotSubnet = freezed,Object? isHotspotActive = null,}) {
  return _then(_self.copyWith(
wifiIp: freezed == wifiIp ? _self.wifiIp : wifiIp // ignore: cast_nullable_to_non_nullable
as String?,cellularIp: freezed == cellularIp ? _self.cellularIp : cellularIp // ignore: cast_nullable_to_non_nullable
as String?,hotspotIp: freezed == hotspotIp ? _self.hotspotIp : hotspotIp // ignore: cast_nullable_to_non_nullable
as String?,hotspotSubnet: freezed == hotspotSubnet ? _self.hotspotSubnet : hotspotSubnet // ignore: cast_nullable_to_non_nullable
as String?,isHotspotActive: null == isHotspotActive ? _self.isHotspotActive : isHotspotActive // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [NetworkInfo].
extension NetworkInfoPatterns on NetworkInfo {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _NetworkInfo value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _NetworkInfo() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _NetworkInfo value)  $default,){
final _that = this;
switch (_that) {
case _NetworkInfo():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _NetworkInfo value)?  $default,){
final _that = this;
switch (_that) {
case _NetworkInfo() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String? wifiIp,  String? cellularIp,  String? hotspotIp,  String? hotspotSubnet,  bool isHotspotActive)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _NetworkInfo() when $default != null:
return $default(_that.wifiIp,_that.cellularIp,_that.hotspotIp,_that.hotspotSubnet,_that.isHotspotActive);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String? wifiIp,  String? cellularIp,  String? hotspotIp,  String? hotspotSubnet,  bool isHotspotActive)  $default,) {final _that = this;
switch (_that) {
case _NetworkInfo():
return $default(_that.wifiIp,_that.cellularIp,_that.hotspotIp,_that.hotspotSubnet,_that.isHotspotActive);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String? wifiIp,  String? cellularIp,  String? hotspotIp,  String? hotspotSubnet,  bool isHotspotActive)?  $default,) {final _that = this;
switch (_that) {
case _NetworkInfo() when $default != null:
return $default(_that.wifiIp,_that.cellularIp,_that.hotspotIp,_that.hotspotSubnet,_that.isHotspotActive);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _NetworkInfo implements NetworkInfo {
  const _NetworkInfo({this.wifiIp, this.cellularIp, this.hotspotIp, this.hotspotSubnet, required this.isHotspotActive});
  factory _NetworkInfo.fromJson(Map<String, dynamic> json) => _$NetworkInfoFromJson(json);

@override final  String? wifiIp;
@override final  String? cellularIp;
@override final  String? hotspotIp;
@override final  String? hotspotSubnet;
@override final  bool isHotspotActive;

/// Create a copy of NetworkInfo
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$NetworkInfoCopyWith<_NetworkInfo> get copyWith => __$NetworkInfoCopyWithImpl<_NetworkInfo>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$NetworkInfoToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _NetworkInfo&&(identical(other.wifiIp, wifiIp) || other.wifiIp == wifiIp)&&(identical(other.cellularIp, cellularIp) || other.cellularIp == cellularIp)&&(identical(other.hotspotIp, hotspotIp) || other.hotspotIp == hotspotIp)&&(identical(other.hotspotSubnet, hotspotSubnet) || other.hotspotSubnet == hotspotSubnet)&&(identical(other.isHotspotActive, isHotspotActive) || other.isHotspotActive == isHotspotActive));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,wifiIp,cellularIp,hotspotIp,hotspotSubnet,isHotspotActive);

@override
String toString() {
  return 'NetworkInfo(wifiIp: $wifiIp, cellularIp: $cellularIp, hotspotIp: $hotspotIp, hotspotSubnet: $hotspotSubnet, isHotspotActive: $isHotspotActive)';
}


}

/// @nodoc
abstract mixin class _$NetworkInfoCopyWith<$Res> implements $NetworkInfoCopyWith<$Res> {
  factory _$NetworkInfoCopyWith(_NetworkInfo value, $Res Function(_NetworkInfo) _then) = __$NetworkInfoCopyWithImpl;
@override @useResult
$Res call({
 String? wifiIp, String? cellularIp, String? hotspotIp, String? hotspotSubnet, bool isHotspotActive
});




}
/// @nodoc
class __$NetworkInfoCopyWithImpl<$Res>
    implements _$NetworkInfoCopyWith<$Res> {
  __$NetworkInfoCopyWithImpl(this._self, this._then);

  final _NetworkInfo _self;
  final $Res Function(_NetworkInfo) _then;

/// Create a copy of NetworkInfo
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? wifiIp = freezed,Object? cellularIp = freezed,Object? hotspotIp = freezed,Object? hotspotSubnet = freezed,Object? isHotspotActive = null,}) {
  return _then(_NetworkInfo(
wifiIp: freezed == wifiIp ? _self.wifiIp : wifiIp // ignore: cast_nullable_to_non_nullable
as String?,cellularIp: freezed == cellularIp ? _self.cellularIp : cellularIp // ignore: cast_nullable_to_non_nullable
as String?,hotspotIp: freezed == hotspotIp ? _self.hotspotIp : hotspotIp // ignore: cast_nullable_to_non_nullable
as String?,hotspotSubnet: freezed == hotspotSubnet ? _self.hotspotSubnet : hotspotSubnet // ignore: cast_nullable_to_non_nullable
as String?,isHotspotActive: null == isHotspotActive ? _self.isHotspotActive : isHotspotActive // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
