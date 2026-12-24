import '../core/network/api_client.dart';
import '../models/course.dart';
import '../models/hostel.dart';
import '../models/profile.dart';
import '../models/study_year.dart';

class ProfileService {
  final ApiClient _api;

  ProfileService(this._api);

  Future<Profile?> getCurrentProfile() async {
    final data = await _api.get('/auth/me');
    if (data == null) return null;
    return Profile.fromJson(data as Map<String, dynamic>);
  }

  Future<List<Hostel>> getHostels() async {
    final data = await _api.get('/hostels', auth: false) as List<dynamic>;
    return data
        .map((json) => Hostel.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  Future<List<Course>> getCourses() async {
    final data = await _api.get('/courses', auth: false) as List<dynamic>;
    return data
        .map((json) => Course.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  Future<List<StudyYear>> getStudyYears() async {
    final data = await _api.get('/study-years', auth: false) as List<dynamic>;
    return data
        .map((json) => StudyYear.fromJson(json as Map<String, dynamic>))
        .toList();
  }
}
