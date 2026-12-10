import 'package:equatable/equatable.dart';

/// Delivery slot returned by GET /delivery-slots.
class DeliverySlotModel extends Equatable {
  final String id;
  final String name;
  final String startTime;
  final String endTime;
  final int maxOrders;
  final bool isActive;

  const DeliverySlotModel({
    required this.id,
    required this.name,
    required this.startTime,
    required this.endTime,
    this.maxOrders = 50,
    this.isActive = true,
  });

  factory DeliverySlotModel.fromJson(Map<String, dynamic> json) {
    String s(dynamic v) => v == null ? '' : v.toString();
    int i(dynamic v) =>
        v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 50;

    return DeliverySlotModel(
      id: s(json['id']),
      name: s(json['name']),
      startTime: s(json['startTime']),
      endTime: s(json['endTime']),
      maxOrders: i(json['maxOrders']),
      isActive: json['isActive'] != false,
    );
  }

  @override
  List<Object?> get props => [id, name, startTime, endTime, maxOrders, isActive];
}

