/// A service a provider can offer (plumbing, electrical, ...).
/// Read from the `categories` collection, which only admins manage.
class ServiceCategory {
  const ServiceCategory({
    required this.id,
    required this.name,
    this.sortOrder = 0,
  });

  final String id;
  final String name;
  final int sortOrder;

  factory ServiceCategory.fromMap(String id, Map<String, dynamic> data) {
    final name = data['name'];
    final order = data['sortOrder'];
    return ServiceCategory(
      id: id,
      name: name is String && name.isNotEmpty ? name : id,
      sortOrder: order is num ? order.toInt() : 0,
    );
  }
}
