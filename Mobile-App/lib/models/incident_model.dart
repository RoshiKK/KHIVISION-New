// lib/models/incident_model.dart

import 'package:flutter/material.dart';

class Incident {
  final String id;
  final ReportedBy reportedBy;
  final String description;
  final String category;
  final String priority;
  final Location location;
  final List<Photo> photos;
  final String status;
  final String driverStatus;
  final String hospitalStatus; // Added back
  final AssignedTo? assignedTo;
  final PatientStatus? patientStatus; // Added back
  final Map<String, dynamic>? timestamps;
  final List<dynamic>? actions;
  final int? aiDetectionScore;
  final bool? verificationNeeded;
  final double? hospitalLatitude;
  final double? hospitalLongitude;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  Incident({
    required this.id,
    required this.reportedBy,
    required this.description,
    required this.category,
    required this.priority,
    required this.location,
    required this.photos,
    required this.status,
    required this.driverStatus,
    this.hospitalStatus = 'none',
    this.assignedTo,
    this.patientStatus,
    this.timestamps,
    this.actions,
    this.aiDetectionScore,
    this.verificationNeeded,
    this.hospitalLatitude,
    this.hospitalLongitude,
    this.createdAt,
    this.updatedAt,
  });

  factory Incident.fromJson(Map<String, dynamic> json) {
    final String id = json['_id']?.toString() ?? json['id']?.toString() ?? '';

    ReportedBy reportedBy;
    if (json['reportedBy'] is Map) {
      reportedBy = ReportedBy.fromJson(
          Map<String, dynamic>.from(json['reportedBy'] as Map));
    } else {
      reportedBy = ReportedBy(
        id: json['reportedBy']?.toString() ?? '',
        name: 'Unknown',
        email: '',
        phone: '',
      );
    }

    Location location = Location.fromJson(
      json['location'] is Map
          ? Map<String, dynamic>.from(json['location'] as Map)
          : {},
    );

    List<Photo> photos = [];
    if (json['photos'] is List) {
      photos = (json['photos'] as List).map((p) {
        if (p is Map) {
          return Photo.fromJson(Map<String, dynamic>.from(p));
        } else if (p is String) {
          return Photo(filename: p, originalName: p, url: '');
        }
        return Photo(filename: '', originalName: '', url: '');
      }).toList();
    }

    AssignedTo? assignedTo;
    if (json['assignedTo'] is Map) {
      assignedTo = AssignedTo.fromJson(
          Map<String, dynamic>.from(json['assignedTo'] as Map));
    }

    PatientStatus? patientStatus;
    if (json['patientStatus'] is Map) {
      patientStatus = PatientStatus.fromJson(
          Map<String, dynamic>.from(json['patientStatus'] as Map));
    }

    DateTime? createdAt =
        json['createdAt'] != null ? DateTime.tryParse(json['createdAt'].toString()) : null;
    DateTime? updatedAt =
        json['updatedAt'] != null ? DateTime.tryParse(json['updatedAt'].toString()) : null;

    return Incident(
      id: id,
      reportedBy: reportedBy,
      description: json['description'] ?? 'Accident reported',
      category: json['category'] ?? 'Accident',
      priority: json['priority'] ?? 'high',
      location: location,
      photos: photos,
      status: json['status'] ?? 'pending',
      driverStatus: json['driverStatus'] ?? 'assigned', // Reverted default to 'assigned'
      hospitalStatus: json['hospitalStatus'] ?? 'none',
      assignedTo: assignedTo,
      patientStatus: patientStatus,
      timestamps: json['timestamps'] is Map
          ? Map<String, dynamic>.from(json['timestamps'] as Map)
          : null,
      actions: json['actions'] is List ? json['actions'] as List : null,
      aiDetectionScore: json['aiDetectionScore'] != null ? (json['aiDetectionScore'] as num).toInt() : null,
      verificationNeeded: json['verificationNeeded'] as bool?,
      hospitalLatitude: json['hospitalLatitude'] != null ? (json['hospitalLatitude'] as num).toDouble() : null,
      hospitalLongitude: json['hospitalLongitude'] != null ? (json['hospitalLongitude'] as num).toDouble() : null,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'reportedBy': reportedBy.toJson(),
      'description': description,
      'category': category,
      'priority': priority,
      'location': location.toJson(),
      'photos': photos.map((p) => p.toJson()).toList(),
      'status': status,
      'driverStatus': driverStatus,
      'hospitalStatus': hospitalStatus,
      'assignedTo': assignedTo?.toJson(),
      'patientStatus': patientStatus?.toJson(),
      'timestamps': timestamps,
      'actions': actions,
      'aiDetectionScore': aiDetectionScore,
      'verificationNeeded': verificationNeeded,
      'hospitalLatitude': hospitalLatitude,
      'hospitalLongitude': hospitalLongitude,
      'createdAt': createdAt?.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),
    };
  }

  bool get isActive {
    final s = ['in progress', 'in_progress', 'assigned', 'enroute', 'approved', 'verification_needed', 'pending'];
    return s.contains(status.toLowerCase()) || s.contains(driverStatus.toLowerCase());
  }

  bool get isResolved {
    return ['resolved', 'completed'].contains(status.toLowerCase());
  }

  String get displayStatus {
    if (driverStatus.toLowerCase() == 'assigned') return 'Assigned';
    if (driverStatus.toLowerCase() == 'arrived') return 'Arrived';
    return status;
  }

  String get assignedDriverName => assignedTo?.driverName ?? 'Not assigned';
  String get assignedDepartment => assignedTo?.department ?? 'Pending';
  String get assignedHospital => patientStatus?.hospital ?? 'Not assigned';
  String get patientCondition => patientStatus?.condition ?? 'Not specified';
  
  DateTime? get assignedAt => assignedTo?.assignedAt;
  String get reporterName => reportedBy.name;
  String get reporterEmail => reportedBy.email;
  String get reporterPhone => reportedBy.phone;

  Color get statusColor {
    switch (status.toLowerCase()) {
      case 'resolved':
      case 'admitted':
      case 'delivered':
      case 'completed':
        return const Color(0xFFC62828);
      case 'in progress':
      case 'in_progress':
      case 'approved':
        return const Color(0xFFC62828);
      case 'pending':
      case 'verification_needed':
        return const Color(0xFFED6C02);
      default:
        return const Color(0xFF757575);
    }
  }

  IconData get statusIcon {
    switch (status.toLowerCase()) {
      case 'resolved':
      case 'admitted':
      case 'delivered':
      case 'completed':
        return Icons.check_circle_rounded;
      case 'in progress':
      case 'in_progress':
      case 'approved':
        return Icons.sync_rounded;
      case 'pending':
      case 'verification_needed':
        return Icons.schedule_rounded;
      default:
        return Icons.info_rounded;
    }
  }

  Incident copyWith({
    String? id,
    ReportedBy? reportedBy,
    String? description,
    String? category,
    String? priority,
    Location? location,
    List<Photo>? photos,
    String? status,
    String? driverStatus,
    String? hospitalStatus,
    AssignedTo? assignedTo,
    PatientStatus? patientStatus,
    Map<String, dynamic>? timestamps,
    List<dynamic>? actions,
    int? aiDetectionScore,
    bool? verificationNeeded,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Incident(
      id: id ?? this.id,
      reportedBy: reportedBy ?? this.reportedBy,
      description: description ?? this.description,
      category: category ?? this.category,
      priority: priority ?? this.priority,
      location: location ?? this.location,
      photos: photos ?? this.photos,
      status: status ?? this.status,
      driverStatus: driverStatus ?? this.driverStatus,
      hospitalStatus: hospitalStatus ?? this.hospitalStatus,
      assignedTo: assignedTo ?? this.assignedTo,
      patientStatus: patientStatus ?? this.patientStatus,
      timestamps: timestamps ?? this.timestamps,
      actions: actions ?? this.actions,
      aiDetectionScore: aiDetectionScore ?? this.aiDetectionScore,
      verificationNeeded: verificationNeeded ?? this.verificationNeeded,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class ReportedBy {
  final String id;
  final String name;
  final String email;
  final String phone;

  ReportedBy({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
  });

  factory ReportedBy.fromJson(Map<String, dynamic> json) {
    return ReportedBy(
      id: json['_id']?.toString() ?? '',
      name: json['name'] ?? 'Unknown',
      email: json['email'] ?? '',
      phone: json['phone'] ?? '',
    );
  }

  Map<String, dynamic> toJson() =>
      {'_id': id, 'name': name, 'email': email, 'phone': phone};
}

class Location {
  final String type;
  final List<double> coordinates;
  final String address;

  Location({
    required this.type,
    required this.coordinates,
    required this.address,
  });

  factory Location.fromJson(Map<String, dynamic> json) {
    List<double> coordinates = [];
    if (json['coordinates'] is List) {
      coordinates =
          (json['coordinates'] as List).map((c) => (c as num).toDouble()).toList();
    }
    return Location(
      type: json['type'] ?? 'Point',
      coordinates: coordinates,
      address: json['address'] ?? 'Address not available',
    );
  }

  Map<String, dynamic> toJson() =>
      {'type': type, 'coordinates': coordinates, 'address': address};

  double? get latitude => coordinates.length > 1 ? coordinates[1] : null;
  double? get longitude => coordinates.isNotEmpty ? coordinates[0] : null;
}

class Photo {
  final String filename;
  final String originalName;
  final String url;
  final int? size;
  final String? mimetype;
  final DateTime? uploadedAt;

  Photo({
    required this.filename,
    required this.originalName,
    this.url = '',
    this.size,
    this.mimetype,
    this.uploadedAt,
  });

  factory Photo.fromJson(Map<String, dynamic> json) {
    return Photo(
      filename: json['filename'] ?? '',
      originalName: json['originalName'] ?? '',
      url: json['url'] ?? '',
      size: json['size'],
      mimetype: json['mimetype'],
      uploadedAt: json['uploadedAt'] != null
          ? DateTime.tryParse(json['uploadedAt'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'filename': filename,
        'originalName': originalName,
        'url': url,
        'size': size,
        'mimetype': mimetype,
        'uploadedAt': uploadedAt?.toIso8601String(),
      };
}

class AssignedTo {
  final String department;
  final String driver;
  final String driverName;
  final DateTime assignedAt;

  AssignedTo({
    required this.department,
    required this.driver,
    required this.driverName,
    required this.assignedAt,
  });

  factory AssignedTo.fromJson(Map<String, dynamic> json) {
    String driverId = '';
    String driverName = json['driverName']?.toString() ?? 'Unknown';

    final rawDriver = json['driver'];
    if (rawDriver is String) {
      driverId = rawDriver;
    } else if (rawDriver is Map) {
      driverId = rawDriver['_id']?.toString() ?? '';
      if (driverName == 'Unknown' || driverName.isEmpty) {
        driverName = rawDriver['name']?.toString() ?? 'Unknown';
      }
    }

    return AssignedTo(
      department: json['department']?.toString() ?? 'Not assigned',
      driver: driverId,
      driverName: driverName,
      assignedAt: json['assignedAt'] != null
          ? DateTime.tryParse(json['assignedAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'department': department,
    'driver': driver,
    'driverName': driverName,
    'assignedAt': assignedAt.toIso8601String(),
  };
}

class PatientStatus {
  final String condition;
  final String hospital;
  final String? hospitalId;
  final String? bedNumber;
  final String? doctor;
  final String status;
  final String? medicalNotes;
  final DateTime? updatedAt;

  PatientStatus({
    required this.condition,
    required this.hospital,
    this.hospitalId,
    this.bedNumber,
    this.doctor,
    required this.status,
    this.medicalNotes,
    this.updatedAt,
  });

  factory PatientStatus.fromJson(Map<String, dynamic> json) {
    return PatientStatus(
      condition: json['condition'] ?? 'Unknown',
      hospital: json['hospital'] ?? 'Not assigned',
      hospitalId: json['hospitalId'],
      bedNumber: json['bedNumber'],
      doctor: json['doctor'],
      status: json['status'] ?? 'none',
      medicalNotes: json['medicalNotes'],
      updatedAt: json['updatedAt'] != null 
          ? DateTime.tryParse(json['updatedAt'].toString()) 
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'condition': condition,
    'hospital': hospital,
    'hospitalId': hospitalId,
    'bedNumber': bedNumber,
    'doctor': doctor,
    'status': status,
    'medicalNotes': medicalNotes,
    'updatedAt': updatedAt?.toIso8601String(),
  };
}

class IncidentResponse {
  final bool success;
  final int? count;
  final int? total;
  final Pagination? pagination;
  final List<Incident> data;

  IncidentResponse({
    required this.success,
    this.count,
    this.total,
    this.pagination,
    required this.data,
  });

  factory IncidentResponse.fromJson(Map<String, dynamic> json) {
    List<Incident> incidents = [];
    List<dynamic>? rawList;

    if (json['data'] is List) {
      rawList = json['data'] as List;
    } else if (json['data'] is Map) {
      final inner = Map<String, dynamic>.from(json['data'] as Map);
      if (inner['_id'] != null) {
        incidents = [Incident.fromJson(inner)];
      } else {
        rawList = _findList(inner);
      }
    } else {
      rawList = _findList(json);
    }

    if (incidents.isEmpty && rawList == null && json['_id'] != null) {
      incidents = [Incident.fromJson(json)];
    }

    if (rawList != null) {
      incidents = rawList
          .whereType<Map>()
          .map((item) => Incident.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    }

    return IncidentResponse(
      success: json['success'] ?? true,
      count: json['count'],
      total: json['total'],
      pagination: _parsePagination(json),
      data: incidents,
    );
  }

  static List<dynamic>? _findList(Map<String, dynamic> map) {
    for (final key in ['incidents', 'data', 'results', 'items', 'cases', 'records']) {
      if (map[key] is List) return map[key] as List;
    }
    for (final entry in map.entries) {
      if (entry.value is List) return entry.value as List;
    }
    return null;
  }

  static Pagination? _parsePagination(Map<String, dynamic> json) {
    if (json['pagination'] is Map) {
      return Pagination.fromJson(Map<String, dynamic>.from(json['pagination'] as Map));
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'success': success,
        'count': count,
        'total': total,
        'pagination': pagination?.toJson(),
        'data': data.map((i) => i.toJson()).toList(),
      };
}

class Pagination {
  final int page;
  final int pages;
  final int limit;

  Pagination({required this.page, required this.pages, required this.limit});

  factory Pagination.fromJson(Map<String, dynamic> json) {
    return Pagination(
      page: json['page'] ?? 0,
      pages: json['pages'] ?? 0,
      limit: json['limit'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {'page': page, 'pages': pages, 'limit': limit};
}