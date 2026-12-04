// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'gps_position.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$GpsPosition {

 double get latitude; double get longitude; double? get altitude; double? get speed; double? get heading; double? get accuracy; DateTime get timestamp; bool get hasFix; double? get verticalAccuracy; double? get headingAccuracy; double? get verticalSpeed; bool get isMocked;
/// Create a copy of GpsPosition
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$GpsPositionCopyWith<GpsPosition> get copyWith => _$GpsPositionCopyWithImpl<GpsPosition>(this as GpsPosition, _$identity);

  /// Serializes this GpsPosition to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is GpsPosition&&(identical(other.latitude, latitude) || other.latitude == latitude)&&(identical(other.longitude, longitude) || other.longitude == longitude)&&(identical(other.altitude, altitude) || other.altitude == altitude)&&(identical(other.speed, speed) || other.speed == speed)&&(identical(other.heading, heading) || other.heading == heading)&&(identical(other.accuracy, accuracy) || other.accuracy == accuracy)&&(identical(other.timestamp, timestamp) || other.timestamp == timestamp)&&(identical(other.hasFix, hasFix) || other.hasFix == hasFix)&&(identical(other.verticalAccuracy, verticalAccuracy) || other.verticalAccuracy == verticalAccuracy)&&(identical(other.headingAccuracy, headingAccuracy) || other.headingAccuracy == headingAccuracy)&&(identical(other.verticalSpeed, verticalSpeed) || other.verticalSpeed == verticalSpeed)&&(identical(other.isMocked, isMocked) || other.isMocked == isMocked));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,latitude,longitude,altitude,speed,heading,accuracy,timestamp,hasFix,verticalAccuracy,headingAccuracy,verticalSpeed,isMocked);

@override
String toString() {
  return 'GpsPosition(latitude: $latitude, longitude: $longitude, altitude: $altitude, speed: $speed, heading: $heading, accuracy: $accuracy, timestamp: $timestamp, hasFix: $hasFix, verticalAccuracy: $verticalAccuracy, headingAccuracy: $headingAccuracy, verticalSpeed: $verticalSpeed, isMocked: $isMocked)';
}


}

/// @nodoc
abstract mixin class $GpsPositionCopyWith<$Res>  {
  factory $GpsPositionCopyWith(GpsPosition value, $Res Function(GpsPosition) _then) = _$GpsPositionCopyWithImpl;
@useResult
$Res call({
 double latitude, double longitude, double? altitude, double? speed, double? heading, double? accuracy, DateTime timestamp, bool hasFix, double? verticalAccuracy, double? headingAccuracy, double? verticalSpeed, bool isMocked
});




}
/// @nodoc
class _$GpsPositionCopyWithImpl<$Res>
    implements $GpsPositionCopyWith<$Res> {
  _$GpsPositionCopyWithImpl(this._self, this._then);

  final GpsPosition _self;
  final $Res Function(GpsPosition) _then;

/// Create a copy of GpsPosition
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? latitude = null,Object? longitude = null,Object? altitude = freezed,Object? speed = freezed,Object? heading = freezed,Object? accuracy = freezed,Object? timestamp = null,Object? hasFix = null,Object? verticalAccuracy = freezed,Object? headingAccuracy = freezed,Object? verticalSpeed = freezed,Object? isMocked = null,}) {
  return _then(_self.copyWith(
latitude: null == latitude ? _self.latitude : latitude // ignore: cast_nullable_to_non_nullable
as double,longitude: null == longitude ? _self.longitude : longitude // ignore: cast_nullable_to_non_nullable
as double,altitude: freezed == altitude ? _self.altitude : altitude // ignore: cast_nullable_to_non_nullable
as double?,speed: freezed == speed ? _self.speed : speed // ignore: cast_nullable_to_non_nullable
as double?,heading: freezed == heading ? _self.heading : heading // ignore: cast_nullable_to_non_nullable
as double?,accuracy: freezed == accuracy ? _self.accuracy : accuracy // ignore: cast_nullable_to_non_nullable
as double?,timestamp: null == timestamp ? _self.timestamp : timestamp // ignore: cast_nullable_to_non_nullable
as DateTime,hasFix: null == hasFix ? _self.hasFix : hasFix // ignore: cast_nullable_to_non_nullable
as bool,verticalAccuracy: freezed == verticalAccuracy ? _self.verticalAccuracy : verticalAccuracy // ignore: cast_nullable_to_non_nullable
as double?,headingAccuracy: freezed == headingAccuracy ? _self.headingAccuracy : headingAccuracy // ignore: cast_nullable_to_non_nullable
as double?,verticalSpeed: freezed == verticalSpeed ? _self.verticalSpeed : verticalSpeed // ignore: cast_nullable_to_non_nullable
as double?,isMocked: null == isMocked ? _self.isMocked : isMocked // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [GpsPosition].
extension GpsPositionPatterns on GpsPosition {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _GpsPosition value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _GpsPosition() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _GpsPosition value)  $default,){
final _that = this;
switch (_that) {
case _GpsPosition():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _GpsPosition value)?  $default,){
final _that = this;
switch (_that) {
case _GpsPosition() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( double latitude,  double longitude,  double? altitude,  double? speed,  double? heading,  double? accuracy,  DateTime timestamp,  bool hasFix,  double? verticalAccuracy,  double? headingAccuracy,  double? verticalSpeed,  bool isMocked)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _GpsPosition() when $default != null:
return $default(_that.latitude,_that.longitude,_that.altitude,_that.speed,_that.heading,_that.accuracy,_that.timestamp,_that.hasFix,_that.verticalAccuracy,_that.headingAccuracy,_that.verticalSpeed,_that.isMocked);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( double latitude,  double longitude,  double? altitude,  double? speed,  double? heading,  double? accuracy,  DateTime timestamp,  bool hasFix,  double? verticalAccuracy,  double? headingAccuracy,  double? verticalSpeed,  bool isMocked)  $default,) {final _that = this;
switch (_that) {
case _GpsPosition():
return $default(_that.latitude,_that.longitude,_that.altitude,_that.speed,_that.heading,_that.accuracy,_that.timestamp,_that.hasFix,_that.verticalAccuracy,_that.headingAccuracy,_that.verticalSpeed,_that.isMocked);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( double latitude,  double longitude,  double? altitude,  double? speed,  double? heading,  double? accuracy,  DateTime timestamp,  bool hasFix,  double? verticalAccuracy,  double? headingAccuracy,  double? verticalSpeed,  bool isMocked)?  $default,) {final _that = this;
switch (_that) {
case _GpsPosition() when $default != null:
return $default(_that.latitude,_that.longitude,_that.altitude,_that.speed,_that.heading,_that.accuracy,_that.timestamp,_that.hasFix,_that.verticalAccuracy,_that.headingAccuracy,_that.verticalSpeed,_that.isMocked);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _GpsPosition implements GpsPosition {
  const _GpsPosition({required this.latitude, required this.longitude, this.altitude, this.speed, this.heading, this.accuracy, required this.timestamp, required this.hasFix, this.verticalAccuracy, this.headingAccuracy, this.verticalSpeed, this.isMocked = false});
  factory _GpsPosition.fromJson(Map<String, dynamic> json) => _$GpsPositionFromJson(json);

@override final  double latitude;
@override final  double longitude;
@override final  double? altitude;
@override final  double? speed;
@override final  double? heading;
@override final  double? accuracy;
@override final  DateTime timestamp;
@override final  bool hasFix;
@override final  double? verticalAccuracy;
@override final  double? headingAccuracy;
@override final  double? verticalSpeed;
@override@JsonKey() final  bool isMocked;

/// Create a copy of GpsPosition
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$GpsPositionCopyWith<_GpsPosition> get copyWith => __$GpsPositionCopyWithImpl<_GpsPosition>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$GpsPositionToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _GpsPosition&&(identical(other.latitude, latitude) || other.latitude == latitude)&&(identical(other.longitude, longitude) || other.longitude == longitude)&&(identical(other.altitude, altitude) || other.altitude == altitude)&&(identical(other.speed, speed) || other.speed == speed)&&(identical(other.heading, heading) || other.heading == heading)&&(identical(other.accuracy, accuracy) || other.accuracy == accuracy)&&(identical(other.timestamp, timestamp) || other.timestamp == timestamp)&&(identical(other.hasFix, hasFix) || other.hasFix == hasFix)&&(identical(other.verticalAccuracy, verticalAccuracy) || other.verticalAccuracy == verticalAccuracy)&&(identical(other.headingAccuracy, headingAccuracy) || other.headingAccuracy == headingAccuracy)&&(identical(other.verticalSpeed, verticalSpeed) || other.verticalSpeed == verticalSpeed)&&(identical(other.isMocked, isMocked) || other.isMocked == isMocked));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,latitude,longitude,altitude,speed,heading,accuracy,timestamp,hasFix,verticalAccuracy,headingAccuracy,verticalSpeed,isMocked);

@override
String toString() {
  return 'GpsPosition(latitude: $latitude, longitude: $longitude, altitude: $altitude, speed: $speed, heading: $heading, accuracy: $accuracy, timestamp: $timestamp, hasFix: $hasFix, verticalAccuracy: $verticalAccuracy, headingAccuracy: $headingAccuracy, verticalSpeed: $verticalSpeed, isMocked: $isMocked)';
}


}

/// @nodoc
abstract mixin class _$GpsPositionCopyWith<$Res> implements $GpsPositionCopyWith<$Res> {
  factory _$GpsPositionCopyWith(_GpsPosition value, $Res Function(_GpsPosition) _then) = __$GpsPositionCopyWithImpl;
@override @useResult
$Res call({
 double latitude, double longitude, double? altitude, double? speed, double? heading, double? accuracy, DateTime timestamp, bool hasFix, double? verticalAccuracy, double? headingAccuracy, double? verticalSpeed, bool isMocked
});




}
/// @nodoc
class __$GpsPositionCopyWithImpl<$Res>
    implements _$GpsPositionCopyWith<$Res> {
  __$GpsPositionCopyWithImpl(this._self, this._then);

  final _GpsPosition _self;
  final $Res Function(_GpsPosition) _then;

/// Create a copy of GpsPosition
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? latitude = null,Object? longitude = null,Object? altitude = freezed,Object? speed = freezed,Object? heading = freezed,Object? accuracy = freezed,Object? timestamp = null,Object? hasFix = null,Object? verticalAccuracy = freezed,Object? headingAccuracy = freezed,Object? verticalSpeed = freezed,Object? isMocked = null,}) {
  return _then(_GpsPosition(
latitude: null == latitude ? _self.latitude : latitude // ignore: cast_nullable_to_non_nullable
as double,longitude: null == longitude ? _self.longitude : longitude // ignore: cast_nullable_to_non_nullable
as double,altitude: freezed == altitude ? _self.altitude : altitude // ignore: cast_nullable_to_non_nullable
as double?,speed: freezed == speed ? _self.speed : speed // ignore: cast_nullable_to_non_nullable
as double?,heading: freezed == heading ? _self.heading : heading // ignore: cast_nullable_to_non_nullable
as double?,accuracy: freezed == accuracy ? _self.accuracy : accuracy // ignore: cast_nullable_to_non_nullable
as double?,timestamp: null == timestamp ? _self.timestamp : timestamp // ignore: cast_nullable_to_non_nullable
as DateTime,hasFix: null == hasFix ? _self.hasFix : hasFix // ignore: cast_nullable_to_non_nullable
as bool,verticalAccuracy: freezed == verticalAccuracy ? _self.verticalAccuracy : verticalAccuracy // ignore: cast_nullable_to_non_nullable
as double?,headingAccuracy: freezed == headingAccuracy ? _self.headingAccuracy : headingAccuracy // ignore: cast_nullable_to_non_nullable
as double?,verticalSpeed: freezed == verticalSpeed ? _self.verticalSpeed : verticalSpeed // ignore: cast_nullable_to_non_nullable
as double?,isMocked: null == isMocked ? _self.isMocked : isMocked // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
