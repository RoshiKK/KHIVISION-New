// lib/services/incident_service.dart

import 'dart:convert';
import 'dart:io';
import 'package:incident_reporting_app/models/incident_model.dart';
import 'api_service.dart';

class IncidentService {
  // ─── Get Incidents with Debug Logs ───────────────────────────────────────
  static Future<IncidentResponse> getIncidents({
    int page = 1,
    int limit = 10,
    String? status,
  }) async {
    print('🔍 IncidentService: Fetching incidents');
    print('   Page: $page, Limit: $limit, Status: $status');
    
    try {
      String endpoint = '/incidents?page=$page&limit=$limit';
      if (status != null && status.isNotEmpty) {
        endpoint += '&status=$status';
      }
      
      print('🌐 GET: $endpoint');
      final response = await ApiService.get(endpoint);
      
      print('📥 Response received:');
      print('   Success: ${response['success']}');
      
      if (response['success'] == true) {
        final incidentResponse = IncidentResponse.fromJson(response);
        print('✅ Successfully parsed ${incidentResponse.data.length} incidents');
        
        // Log first incident for debugging
        if (incidentResponse.data.isNotEmpty) {
          final first = incidentResponse.data.first;
          print('📋 Sample incident:');
          print('   ID: ${first.id}');
          print('   Category: ${first.category}');
          print('   Status: ${first.status}');
          print('   Driver Status: ${first.driverStatus}');
          print('   Hospital Status: ${first.hospitalStatus}');
          print('   Location: ${first.location.address}');
          print('   Photos count: ${first.photos.length}');
          if (first.assignedTo != null) {
            print('   Assigned to: ${first.assignedTo?.driverName}');
            print('   Department: ${first.assignedTo?.department}');
          }
        }
        
        return incidentResponse;
      } else {
        print('❌ API returned success false: ${response['error']}');
        return IncidentResponse(
          success: false,
          data: [],
        );
      }
    } catch (e, stackTrace) {
      print('💥 ERROR in getIncidents: $e');
      print('   Stack trace: $stackTrace');
      return IncidentResponse(
        success: false,
        data: [],
      );
    }
  }

  // ─── Get Single Incident ─────────────────────────────────────────────────
  static Future<Incident?> getIncidentById(String id) async {
    print('🔍 IncidentService: Fetching incident by ID: $id');
    
    try {
      final response = await ApiService.get('/incidents/$id');
      
      print('📥 Response for incident $id:');
      print('   Success: ${response['success']}');
      
      if (response['success'] == true) {
        final incidentResponse = IncidentResponse.fromJson(response);
        if (incidentResponse.data.isNotEmpty) {
          print('✅ Successfully fetched incident: ${incidentResponse.data.first.category}');
          return incidentResponse.data.first;
        }
      }
      
      return null;
    } catch (e) {
      print('💥 Error fetching incident: $e');
      return null;
    }
  }

  // ─── Create Incident ─────────────────────────────────────────────────────
  static Future<Map<String, dynamic>> createIncident(Map<String, dynamic> data) async {
    print('📝 IncidentService: Creating new incident');
    print('   Category: ${data['category']}');
    print('   Priority: ${data['priority']}');
    
    try {
      final response = await ApiService.post('/incidents', data);
      
      print('📥 Create incident response:');
      print('   Success: ${response['success']}');
      
      return response;
    } catch (e) {
      print('💥 Error creating incident: $e');
      return {
        'success': false,
        'error': 'Failed to create incident: $e',
      };
    }
  }

  // ─── Create Direct Emergency ───────────────────────────────────────────────
  static Future<Map<String, dynamic>> createDirectEmergency({
    required Map<String, dynamic> locationData,
    String? description,
    String? driverId,
  }) async {
    print('📝 IncidentService: Creating direct emergency');
    
    try {
      final response = await ApiService.post('/incidents/direct-emergency', {
        'location': locationData,
        'description': description,
        'category': 'Emergency',
        'priority': 'high',
        if (driverId != null) 'driverId': driverId,
      });
      
      return response;
    } catch (e) {
      print('💥 Error creating direct emergency: $e');
      return {
        'success': false,
        'error': 'Failed to create emergency: $e',
      };
    }
  }

  // ─── Create Incident with Photos ─────────────────────────────────────────
  static Future<Map<String, dynamic>> createIncidentWithPhotos(
    Map<String, dynamic> data,
    List<File> photos,
  ) async {
    print('📸 IncidentService: Creating incident with ${photos.length} photos');
    
    try {
      // Prepare the data
      final Map<String, dynamic> formData = {
        'description': data['description'] ?? '',
        'category': data['category'] ?? 'Accident',
        'priority': data['priority'] ?? 'medium',
      'location': json.encode(data['location'] ?? {}), // ✅ Keep encoding — multipart requires strings
    };
      
      print('📤 Sending multipart request with ${photos.length} photos');
      print('📝 Form data: ${formData.keys}');
      
      // Use the postMultipart method
      final response = await ApiService.postMultipart('/incidents', {
        ...formData,
        if (photos.isNotEmpty) 'photos': photos, // Add photos array
      });
      
      print('📥 Create incident with photos response:');
      print('   Success: ${response['success']}');
      
      if (response['success'] == true && response['data'] != null) {
        print('✅ Incident created successfully with ID: ${response['data']['_id']}');
      }
      
      return response;
    } catch (e) {
      print('💥 Error creating incident with photos: $e');
      return {
        'success': false,
        'error': 'Failed to create incident: $e',
      };
    }
  }

  // ─── Approve Incident ────────────────────────────────────────────────────
  static Future<Map<String, dynamic>> approveIncident(
    String incidentId, {
    required String department,
    String? reason,
  }) async {
    print('✅ IncidentService: Approving incident $incidentId');
    print('   Department: $department');
    if (reason != null) print('   Reason: $reason');
    
    try {
      final Map<String, dynamic> data = {
        'department': department,
      };
      if (reason != null && reason.isNotEmpty) {
        data['reason'] = reason;
      }
      
      final response = await ApiService.put(
        '/incidents/$incidentId/approve',
        data,
      );
      
      print('📥 Approve incident response:');
      print('   Success: ${response['success']}');
      
      if (response['success'] == true) {
        print('✅ Incident $incidentId approved and assigned to $department');
        return {
          'success': true,
          'data': response['data'],
          'message': 'Incident approved and assigned to $department',
        };
      } else {
        print('❌ Failed to approve incident: ${response['error']}');
        return {
          'success': false,
          'error': response['error'] ?? 'Failed to approve incident',
        };
      }
    } catch (e) {
      print('💥 Error approving incident: $e');
      return {
        'success': false,
        'error': 'Failed to approve incident: $e',
      };
    }
  }

  // ─── Reject Incident ─────────────────────────────────────────────────────
  static Future<Map<String, dynamic>> rejectIncident(
    String incidentId,
    String reason,
  ) async {
    print('❌ IncidentService: Rejecting incident $incidentId');
    print('   Reason: $reason');
    
    try {
      final response = await ApiService.put(
        '/incidents/$incidentId/reject',
        {'reason': reason},
      );
      
      print('📥 Reject incident response:');
      print('   Success: ${response['success']}');
      
      return response;
    } catch (e) {
      print('💥 Error rejecting incident: $e');
      return {
        'success': false,
        'error': 'Failed to reject incident: $e',
      };
    }
  }

  // ─── Update Driver Status ────────────────────────────────────────────────
  static Future<Map<String, dynamic>> updateDriverStatus(
    String incidentId,
    String status, // 'arrived', 'transporting', 'delivered', 'completed'
  ) async {
    print('🚗 IncidentService: Updating driver status for $incidentId to $status');
    
    try {
      final response = await ApiService.put(
        '/incidents/$incidentId/driver-status',
        {'status': status},
      );
      
      print('📥 Update driver status response:');
      print('   Success: ${response['success']}');
      
      if (response['success'] == true) {
        return {
          'success': true,
          'data': response['data'],
          'message': 'Driver status updated to $status',
        };
      } else {
        return {
          'success': false,
          'error': response['error'] ?? 'Failed to update driver status',
        };
      }
    } catch (e) {
      print('💥 Error updating driver status: $e');
      return {
        'success': false,
        'error': 'Failed to update driver status: $e',
      };
    }
  }

  // ─── Update Patient Pickup Status ────────────────────────────────────────
  static Future<Map<String, dynamic>> updatePatientPickupStatus(
    String incidentId,
    String status, // 'picked_up', 'taken_by_someone', 'expired'
  ) async {
    print('🚑 IncidentService: Updating patient pickup status for $incidentId to $status');
    
    try {
      final response = await ApiService.put(
        '/incidents/$incidentId/patient-pickup',
        {'status': status},
      );
      
      print('📥 Update patient pickup response:');
      print('   Success: ${response['success']}');
      
      if (response['success'] == true) {
        return {
          'success': true,
          'data': response['data'],
          'message': 'Patient pickup status updated to $status',
        };
      } else {
        return {
          'success': false,
          'error': response['error'] ?? 'Failed to update patient pickup status',
        };
      }
    } catch (e) {
      print('💥 Error updating patient pickup status: $e');
      return {
        'success': false,
        'error': 'Failed to update patient pickup status: $e',
      };
    }
  }

  // ─── Get Driver Incidents ────────────────────────────────────────────────
  static Future<IncidentResponse> getDriverIncidents() async {
    print('🚗 IncidentService: Fetching incidents for current driver');
    
    try {
      final response = await ApiService.get('/incidents/driver/my-incidents');
      
      if (response['success'] == true) {
        return IncidentResponse.fromJson(response);
      } else {
        return IncidentResponse(
          success: false,
          data: [],
        );
      }
    } catch (e) {
      print('💥 Error fetching driver incidents: $e');
      return IncidentResponse(
        success: false,
        data: [],
      );
    }
  }

  // ─── Get Hospital Incidents ──────────────────────────────────────────────
  static Future<IncidentResponse> getHospitalIncidents() async {
    print('🏥 IncidentService: Fetching incidents for current hospital');
    
    try {
      final response = await ApiService.get('/incidents/hospital/incidents');
      
      if (response['success'] == true) {
        return IncidentResponse.fromJson(response);
      } else {
        return IncidentResponse(
          success: false,
          data: [],
        );
      }
    } catch (e) {
      print('💥 Error fetching hospital incidents: $e');
      return IncidentResponse(
        success: false,
        data: [],
      );
    }
  }

  // ─── Get Nearby Incidents ────────────────────────────────────────────────
  static Future<IncidentResponse> getNearbyIncidents({
    required double latitude,
    required double longitude,
    double radius = 5.0, // radius in km
  }) async {
    print('📍 IncidentService: Fetching nearby incidents at ($latitude, $longitude)');
    
    try {
      final response = await ApiService.get(
        '/incidents/nearby?lat=$latitude&lng=$longitude&radius=$radius',
      );
      
      if (response['success'] == true) {
        return IncidentResponse.fromJson(response);
      } else {
        return IncidentResponse(
          success: false,
          data: [],
        );
      }
    } catch (e) {
      print('💥 Error fetching nearby incidents: $e');
      return IncidentResponse(
        success: false,
        data: [],
      );
    }
  }

  // ─── Get Drivers by Department ───────────────────────────────────────────
  static Future<Map<String, dynamic>> getDriversByDepartment(String department) async {
    print('🚗 IncidentService: Fetching drivers for department: $department');
    
    try {
      final response = await ApiService.get('/users/drivers/$department');
      
      print('📥 Get drivers response:');
      print('   Success: ${response['success']}');
      
      if (response['success'] == true) {
        print('✅ Successfully fetched ${response['data']?.length ?? 0} drivers');
        return response;
      } else {
        return {
          'success': false,
          'error': response['error'] ?? 'Failed to fetch drivers',
        };
      }
    } catch (e) {
      print('💥 Error fetching drivers: $e');
      return {
        'success': false,
        'error': 'Failed to fetch drivers: $e',
      };
    }
  }

  // ─── Get Department Drivers ──────────────────────────────────────────────
  static Future<Map<String, dynamic>> getDepartmentDrivers() async {
    print('🚗 IncidentService: Fetching drivers for current department');
    
    try {
      final response = await ApiService.get('/users/department/drivers');
      
      if (response['success'] == true) {
        return response;
      } else {
        return {
          'success': false,
          'error': response['error'] ?? 'Failed to fetch drivers',
        };
      }
    } catch (e) {
      print('💥 Error fetching department drivers: $e');
      return {
        'success': false,
        'error': 'Failed to fetch drivers: $e',
      };
    }
  }

  // ─── Helper: Get Image URL from Filename ─────────────────────────────────
  static String getImageUrlFromFilename(String filename) {
    if (filename.isEmpty) return '';
    
    // If it's already a full URL
    if (filename.startsWith('http')) {
      return filename;
    }
    
    // Handle common patterns
    return '${ApiService.baseUrl}/api/upload/image/$filename';
  }

  // ─── COPYWITH METHOD FOR INCIDENT ────────────────────────────────────────
  static Incident copyWith(Incident original, {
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
    DateTime? createdAt,
    DateTime? updatedAt,
    // Additional convenience parameters
    String? department,
    String? driverName,
    String? driverId,
  }) {
    
    // Handle assignedTo update if department, driverName, or driverId is provided
    AssignedTo? updatedAssignedTo = assignedTo ?? original.assignedTo;
    
    if (department != null || driverName != null || driverId != null) {
      updatedAssignedTo = AssignedTo(
        department: department ?? updatedAssignedTo?.department ?? 'Not assigned',
        driver: driverId ?? updatedAssignedTo?.driver ?? '',
        driverName: driverName ?? updatedAssignedTo?.driverName ?? 'Unknown',
        assignedAt: DateTime.now(),
      );
    }
    
    // Handle patientStatus update
    PatientStatus? updatedPatientStatus = patientStatus ?? original.patientStatus;
    
    return Incident(
      id: id ?? original.id,
      reportedBy: reportedBy ?? original.reportedBy,
      description: description ?? original.description,
      category: category ?? original.category,
      priority: priority ?? original.priority,
      location: location ?? original.location,
      photos: photos ?? original.photos,
      status: status ?? original.status,
      driverStatus: driverStatus ?? original.driverStatus,
      hospitalStatus: hospitalStatus ?? original.hospitalStatus,
      assignedTo: updatedAssignedTo,
      patientStatus: updatedPatientStatus,
      createdAt: createdAt ?? original.createdAt,
      updatedAt: updatedAt ?? original.updatedAt,
    );
  }

  // ─── Convenience method for assigning department ─────────────────────────
  static Incident assignDepartment(Incident incident, String department) {
    return copyWith(
      incident,
      department: department,
      status: 'assigned',
    );
  }

  // ─── Convenience method for assigning driver ─────────────────────────────
  static Future<Map<String, dynamic>> assignDriver(Incident incident, String driverId, String department) async {
    print('🚗 IncidentService: Assigning driver $driverId to incident ${incident.id}');
    
    try {
      final response = await ApiService.put(
        '/incidents/${incident.id}/assign',
        {
          'driverId': driverId,
          'department': department,
        },
      );
      
      print('📥 Assign driver response: ${response['success']}');
      return response;
    } catch (e) {
      print('💥 Error in assignDriver API: $e');
      return {
        'success': false,
        'error': 'Failed to assign driver: $e',
      };
    }
  }

  // ─── Convenience method for updating driver status ───────────────────────
  static Incident updateDriverStatus_(Incident incident, String newStatus) {
    return copyWith(
      incident,
      driverStatus: newStatus,
    );
  }

  // ─── Convenience method for updating hospital status ─────────────────────
  static Incident updateHospitalStatus(Incident incident, String newStatus) {
    return copyWith(
      incident,
      hospitalStatus: newStatus,
    );
  }

  // ─── Convenience method for updating patient status ──────────────────────
  static Incident updatePatientStatus(
    Incident incident, {
    required String condition,
    String? hospital,
    String? medicalNotes,
    String? doctor,
    String? bedNumber,
  }) {
    final newPatientStatus = PatientStatus(
      condition: condition,
      hospital: hospital ?? incident.patientStatus?.hospital ?? 'Not assigned',
      medicalNotes: medicalNotes ?? incident.patientStatus?.medicalNotes ?? '',
      doctor: doctor ?? incident.patientStatus?.doctor ?? 'Not assigned',
      bedNumber: bedNumber ?? incident.patientStatus?.bedNumber ?? 'Not assigned',
      status: incident.patientStatus?.status ?? 'none',
    );
    
    return copyWith(
      incident,
      patientStatus: newPatientStatus,
    );
  }

  // ─── Helper to check if server is reachable ──────────────────────────────
  static Future<bool> isServerReachable() async {
    return await ApiService.isServerReachable();
  }

  // ─── Test Connection ─────────────────────────────────────────────────────
  static Future<Map<String, dynamic>> testConnection() async {
    return await ApiService.testConnection();
  }
}