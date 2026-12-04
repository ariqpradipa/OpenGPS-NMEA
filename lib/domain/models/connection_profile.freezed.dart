// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'connection_profile.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$ConnectionProfile {

 String get id; String get name; int get connectionMethodIndex; String get targetIpAddress; int get targetPort; String get multicastGroupAddress; int get socketPort; int get websocketPort; String? get websocketUrl; String get taipDeviceId;
/// Create a copy of ConnectionProfile
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ConnectionProfileCopyWith<ConnectionProfile> get copyWith => _$ConnectionProfileCopyWithImpl<ConnectionProfile>(this as ConnectionProfile, _$identity);

  /// Serializes this ConnectionProfile to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ConnectionProfile&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.connectionMethodIndex, connectionMethodIndex) || other.connectionMethodIndex == connectionMethodIndex)&&(identical(other.targetIpAddress, targetIpAddress) || other.targetIpAddress == targetIpAddress)&&(identical(other.targetPort, targetPort) || other.targetPort == targetPort)&&(identical(other.multicastGroupAddress, multicastGroupAddress) || other.multicastGroupAddress == multicastGroupAddress)&&(identical(other.socketPort, socketPort) || other.socketPort == socketPort)&&(identical(other.websocketPort, websocketPort) || other.websocketPort == websocketPort)&&(identical(other.websocketUrl, websocketUrl) || other.websocketUrl == websocketUrl)&&(identical(other.taipDeviceId, taipDeviceId) || other.taipDeviceId == taipDeviceId));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,id,name,connectionMethodIndex,targetIpAddress,targetPort,multicastGroupAddress,socketPort,websocketPort,websocketUrl,taipDeviceId);

@override
String toString() {
  return 'ConnectionProfile(id: $id, name: $name, connectionMethodIndex: $connectionMethodIndex, targetIpAddress: $targetIpAddress, targetPort: $targetPort, multicastGroupAddress: $multicastGroupAddress, socketPort: $socketPort, websocketPort: $websocketPort, websocketUrl: $websocketUrl, taipDeviceId: $taipDeviceId)';
}


}

/// @nodoc
abstract mixin class $ConnectionProfileCopyWith<$Res>  {
  factory $ConnectionProfileCopyWith(ConnectionProfile value, $Res Function(ConnectionProfile) _then) = _$ConnectionProfileCopyWithImpl;
@useResult
$Res call({
 String id, String name, int connectionMethodIndex, String targetIpAddress, int targetPort, String multicastGroupAddress, int socketPort, int websocketPort, String? websocketUrl, String taipDeviceId
});




}
/// @nodoc
class _$ConnectionProfileCopyWithImpl<$Res>
    implements $ConnectionProfileCopyWith<$Res> {
  _$ConnectionProfileCopyWithImpl(this._self, this._then);

  final ConnectionProfile _self;
  final $Res Function(ConnectionProfile) _then;

/// Create a copy of ConnectionProfile
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? connectionMethodIndex = null,Object? targetIpAddress = null,Object? targetPort = null,Object? multicastGroupAddress = null,Object? socketPort = null,Object? websocketPort = null,Object? websocketUrl = freezed,Object? taipDeviceId = null,}) {
  return _then(_self.copyWith(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,connectionMethodIndex: null == connectionMethodIndex ? _self.connectionMethodIndex : connectionMethodIndex // ignore: cast_nullable_to_non_nullable
as int,targetIpAddress: null == targetIpAddress ? _self.targetIpAddress : targetIpAddress // ignore: cast_nullable_to_non_nullable
as String,targetPort: null == targetPort ? _self.targetPort : targetPort // ignore: cast_nullable_to_non_nullable
as int,multicastGroupAddress: null == multicastGroupAddress ? _self.multicastGroupAddress : multicastGroupAddress // ignore: cast_nullable_to_non_nullable
as String,socketPort: null == socketPort ? _self.socketPort : socketPort // ignore: cast_nullable_to_non_nullable
as int,websocketPort: null == websocketPort ? _self.websocketPort : websocketPort // ignore: cast_nullable_to_non_nullable
as int,websocketUrl: freezed == websocketUrl ? _self.websocketUrl : websocketUrl // ignore: cast_nullable_to_non_nullable
as String?,taipDeviceId: null == taipDeviceId ? _self.taipDeviceId : taipDeviceId // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [ConnectionProfile].
extension ConnectionProfilePatterns on ConnectionProfile {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ConnectionProfile value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ConnectionProfile() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ConnectionProfile value)  $default,){
final _that = this;
switch (_that) {
case _ConnectionProfile():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ConnectionProfile value)?  $default,){
final _that = this;
switch (_that) {
case _ConnectionProfile() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String name,  int connectionMethodIndex,  String targetIpAddress,  int targetPort,  String multicastGroupAddress,  int socketPort,  int websocketPort,  String? websocketUrl,  String taipDeviceId)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ConnectionProfile() when $default != null:
return $default(_that.id,_that.name,_that.connectionMethodIndex,_that.targetIpAddress,_that.targetPort,_that.multicastGroupAddress,_that.socketPort,_that.websocketPort,_that.websocketUrl,_that.taipDeviceId);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String name,  int connectionMethodIndex,  String targetIpAddress,  int targetPort,  String multicastGroupAddress,  int socketPort,  int websocketPort,  String? websocketUrl,  String taipDeviceId)  $default,) {final _that = this;
switch (_that) {
case _ConnectionProfile():
return $default(_that.id,_that.name,_that.connectionMethodIndex,_that.targetIpAddress,_that.targetPort,_that.multicastGroupAddress,_that.socketPort,_that.websocketPort,_that.websocketUrl,_that.taipDeviceId);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String name,  int connectionMethodIndex,  String targetIpAddress,  int targetPort,  String multicastGroupAddress,  int socketPort,  int websocketPort,  String? websocketUrl,  String taipDeviceId)?  $default,) {final _that = this;
switch (_that) {
case _ConnectionProfile() when $default != null:
return $default(_that.id,_that.name,_that.connectionMethodIndex,_that.targetIpAddress,_that.targetPort,_that.multicastGroupAddress,_that.socketPort,_that.websocketPort,_that.websocketUrl,_that.taipDeviceId);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ConnectionProfile implements ConnectionProfile {
  const _ConnectionProfile({required this.id, required this.name, required this.connectionMethodIndex, required this.targetIpAddress, required this.targetPort, required this.multicastGroupAddress, required this.socketPort, required this.websocketPort, this.websocketUrl, required this.taipDeviceId});
  factory _ConnectionProfile.fromJson(Map<String, dynamic> json) => _$ConnectionProfileFromJson(json);

@override final  String id;
@override final  String name;
@override final  int connectionMethodIndex;
@override final  String targetIpAddress;
@override final  int targetPort;
@override final  String multicastGroupAddress;
@override final  int socketPort;
@override final  int websocketPort;
@override final  String? websocketUrl;
@override final  String taipDeviceId;

/// Create a copy of ConnectionProfile
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ConnectionProfileCopyWith<_ConnectionProfile> get copyWith => __$ConnectionProfileCopyWithImpl<_ConnectionProfile>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ConnectionProfileToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _ConnectionProfile&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.connectionMethodIndex, connectionMethodIndex) || other.connectionMethodIndex == connectionMethodIndex)&&(identical(other.targetIpAddress, targetIpAddress) || other.targetIpAddress == targetIpAddress)&&(identical(other.targetPort, targetPort) || other.targetPort == targetPort)&&(identical(other.multicastGroupAddress, multicastGroupAddress) || other.multicastGroupAddress == multicastGroupAddress)&&(identical(other.socketPort, socketPort) || other.socketPort == socketPort)&&(identical(other.websocketPort, websocketPort) || other.websocketPort == websocketPort)&&(identical(other.websocketUrl, websocketUrl) || other.websocketUrl == websocketUrl)&&(identical(other.taipDeviceId, taipDeviceId) || other.taipDeviceId == taipDeviceId));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,id,name,connectionMethodIndex,targetIpAddress,targetPort,multicastGroupAddress,socketPort,websocketPort,websocketUrl,taipDeviceId);

@override
String toString() {
  return 'ConnectionProfile(id: $id, name: $name, connectionMethodIndex: $connectionMethodIndex, targetIpAddress: $targetIpAddress, targetPort: $targetPort, multicastGroupAddress: $multicastGroupAddress, socketPort: $socketPort, websocketPort: $websocketPort, websocketUrl: $websocketUrl, taipDeviceId: $taipDeviceId)';
}


}

/// @nodoc
abstract mixin class _$ConnectionProfileCopyWith<$Res> implements $ConnectionProfileCopyWith<$Res> {
  factory _$ConnectionProfileCopyWith(_ConnectionProfile value, $Res Function(_ConnectionProfile) _then) = __$ConnectionProfileCopyWithImpl;
@override @useResult
$Res call({
 String id, String name, int connectionMethodIndex, String targetIpAddress, int targetPort, String multicastGroupAddress, int socketPort, int websocketPort, String? websocketUrl, String taipDeviceId
});




}
/// @nodoc
class __$ConnectionProfileCopyWithImpl<$Res>
    implements _$ConnectionProfileCopyWith<$Res> {
  __$ConnectionProfileCopyWithImpl(this._self, this._then);

  final _ConnectionProfile _self;
  final $Res Function(_ConnectionProfile) _then;

/// Create a copy of ConnectionProfile
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? connectionMethodIndex = null,Object? targetIpAddress = null,Object? targetPort = null,Object? multicastGroupAddress = null,Object? socketPort = null,Object? websocketPort = null,Object? websocketUrl = freezed,Object? taipDeviceId = null,}) {
  return _then(_ConnectionProfile(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,connectionMethodIndex: null == connectionMethodIndex ? _self.connectionMethodIndex : connectionMethodIndex // ignore: cast_nullable_to_non_nullable
as int,targetIpAddress: null == targetIpAddress ? _self.targetIpAddress : targetIpAddress // ignore: cast_nullable_to_non_nullable
as String,targetPort: null == targetPort ? _self.targetPort : targetPort // ignore: cast_nullable_to_non_nullable
as int,multicastGroupAddress: null == multicastGroupAddress ? _self.multicastGroupAddress : multicastGroupAddress // ignore: cast_nullable_to_non_nullable
as String,socketPort: null == socketPort ? _self.socketPort : socketPort // ignore: cast_nullable_to_non_nullable
as int,websocketPort: null == websocketPort ? _self.websocketPort : websocketPort // ignore: cast_nullable_to_non_nullable
as int,websocketUrl: freezed == websocketUrl ? _self.websocketUrl : websocketUrl // ignore: cast_nullable_to_non_nullable
as String?,taipDeviceId: null == taipDeviceId ? _self.taipDeviceId : taipDeviceId // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
