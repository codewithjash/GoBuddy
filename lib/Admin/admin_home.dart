import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gobuddy/Admin/admin_approved_page.dart';
import 'package:gobuddy/Admin/admin_navigation.dart';
import 'package:gobuddy/Admin/admin_profile.dart';
import 'package:gobuddy/Admin/admin_trips.dart';
import 'package:gobuddy/Admin/booked_trip.dart';
import 'package:gobuddy/Admin/user_trip_reports.dart';
import 'package:gobuddy/Admin/user_trips.dart';
import 'package:gobuddy/pages/search_page.dart';
import 'package:iconsax/iconsax.dart';
import 'package:intl/intl.dart';
import '../const.dart';
import '../models/internet_service.dart';
import '../models/travel_model.dart';
import '../pages/onboard_travel.dart';
import '../pages/place_detail.dart';
import '../pages/setting.dart';
import '../widgets/adminside_populartrip.dart';
import '../widgets/adminside_recomtrip.dart';



class AdminHomePage extends StatefulWidget {
  const AdminHomePage({super.key});

  @override
  State<AdminHomePage> createState() => _AdminHomePageState();
}

class _AdminHomePageState extends State<AdminHomePage> {
  
  String userid = FirebaseAuth.instance.currentUser!.uid;

  List<Trip> trips = [];


  double todayTotal = 0;
  double selectedDateTotal = 0;
  double thisWeekTotal = 0;
  double lastWeekTotal = 0;
  double percentageChange = 0;
  DateTime selectedDate = DateTime.now().subtract(Duration(days: 1));

  @override
  void initState() {
    super.initState();
    fetchTodayTotal();
    fetchSelectedDateTotal(selectedDate);
    fetchWeeklyComparison();
    _checkInternetBeforeLoading();
    checkAndDeleteExpiredTrips();
  }

  Future<void> fetchTodayTotal() async {
    DateTime now = DateTime.now();
    double total = await getTotalForDate(now);
    setState(() {
      todayTotal = total;
    });
  }

  Future<void> fetchSelectedDateTotal(DateTime date) async {
    double total = await getTotalForDate(date);
    setState(() {
      selectedDateTotal = total;
    });
  }

  Future<void> fetchWeeklyComparison() async {
    DateTime now = DateTime.now();
    DateTime thisWeekStart = now.subtract(Duration(days: now.weekday - 1));
    DateTime lastWeekStart = thisWeekStart.subtract(Duration(days: 7));

    double thisWeek = await getTotalForWeek(thisWeekStart);
    double lastWeek = await getTotalForWeek(lastWeekStart);

    setState(() {
      thisWeekTotal = thisWeek;
      lastWeekTotal = lastWeek;
      percentageChange = lastWeek == 0 ? 100 : ((thisWeek - lastWeek) / lastWeek) * 100;
    });
  }

  Future<double> getTotalForDate(DateTime date) async {
    Timestamp startOfDay = Timestamp.fromDate(DateTime(date.year, date.month, date.day, 0, 0, 0));
    Timestamp endOfDay = Timestamp.fromDate(DateTime(date.year, date.month, date.day, 23, 59, 59));

    QuerySnapshot snapshot = await FirebaseFirestore.instance
        .collection('booked_trip')
        .where('timestamp', isGreaterThanOrEqualTo: startOfDay)
        .where('timestamp', isLessThanOrEqualTo: endOfDay)
        .get();

    double total = snapshot.docs.fold(0, (sum, doc) => sum + (doc['totalAmount'] ?? 0));
    return total;
  }

  Future<double> getTotalForWeek(DateTime startOfWeek) async {
    DateTime endOfWeek = startOfWeek.add(Duration(days: 6));
    Timestamp startTimestamp = Timestamp.fromDate(startOfWeek);
    Timestamp endTimestamp = Timestamp.fromDate(endOfWeek);

    QuerySnapshot snapshot = await FirebaseFirestore.instance
        .collection('booked_trip')
        .where('timestamp', isGreaterThanOrEqualTo: startTimestamp)
        .where('timestamp', isLessThanOrEqualTo: endTimestamp)
        .get();

    double total = snapshot.docs.fold(0, (sum, doc) => sum + (doc['totalAmount'] ?? 0));
    return total;
  }

  void _selectDate(BuildContext context) async {
    DateTime? picked = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime(2023),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() {
        selectedDate = picked;
      });
      fetchSelectedDateTotal(picked);
    }
  }

  void _checkInternetBeforeLoading() async {
    bool isConnected = await hasInternetConnection(context);
    if (!isConnected) return; // Stop further execution if no internet
  }

  void checkAndDeleteExpiredTrips() async {
    FirebaseFirestore firestore = FirebaseFirestore.instance;
    Timestamp now = Timestamp.now();

    QuerySnapshot snapshot = await firestore
        .collection("trips")
        .where("tripRole", isEqualTo: "admin")
        .where("tripDone", isEqualTo: false)
        .get(); // Fetch all trips

    for (var doc in snapshot.docs) {
      String endDateTimeString = doc["endDateTime"]; // Stored as a string
      DateTime? endDateTime = parseTimestamp(endDateTimeString);

      if (endDateTime != null) {
        DateTime deleteTime = endDateTime.add(Duration(hours: 24)); // 24 hours after endDateTime
        if (now.toDate().isAfter(deleteTime)) {
          await firestore.collection("trips").doc(doc.id).delete();
          print("Deleted expired trip with ID: ${doc.id}");
        }
      }
    }
  }

// Function to parse the string timestamp to DateTime
  DateTime? parseTimestamp(String timestamp) {
    try {
      return DateTime.parse(timestamp); // Assuming it's in 'yyyy-MM-dd HH:mm:ss' format
    } catch (e) {
      print("Error parsing timestamp: $e");
      return null;
    }
  }

  Stream<int> getPendingRequestsCount() {
    return FirebaseFirestore.instance
        .collection('trips') // Your collection
        .where('isApproved', isEqualTo: false) // Filter unapproved trips
        .snapshots()
        .map((snapshot) => snapshot.docs.length);
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "GoBuddy Admin",
          style: TextStyle(color: Colors.white),
        ),
        backgroundColor: const Color(0xFF134277),
        foregroundColor: Colors.white,
        leading: StreamBuilder<int>(
          stream: getPendingRequestsCount(),
          builder: (context, snapshot) {
            int requestCount = snapshot.data ?? 0;
            bool hasRequests = requestCount > 0;

            return Stack(
              children: [
                IconButton(
                  icon: Icon(Icons.menu), // Drawer icon
                  onPressed: () => Scaffold.of(context).openDrawer(),
                ),
                if (hasRequests) // Show red dot if there are pending requests
                  Positioned(
                    right: 8,
                    top: 8,
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        actions: [
          Container(
            height: MediaQuery.of(context).size.height*0.05,
            width: 45,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(15),
              border: Border.all(
                color: Colors.white60,
              ),
            ),
            padding: const EdgeInsets.all(0),
            child: Stack(
              children: [
                IconButton(
                  icon: const Icon(Iconsax.search_normal,color: Colors.white,), // Cart icon
                  onPressed: () {
                    // Navigate to Add to Cart page
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => SearchTripPage()),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
        ],
      ),
      drawer: Drawer(
        backgroundColor: kBackgroundColor,
        elevation: 16,
        child: ListView(
          padding: EdgeInsets.all(0),
          children: <Widget>[
            Container(
              height: MediaQuery.of(context).size.height * 0.28,
              child: DrawerHeader(
                decoration: BoxDecoration(color: Color(0xFF134277)),
                child: FutureBuilder<DocumentSnapshot>(
                  future: FirebaseFirestore.instance
                      .collection('users')
                      .doc(FirebaseAuth.instance.currentUser?.uid)
                      .get(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return CircularProgressIndicator(); // Loading indicator while fetching data.
                    } else if (snapshot.hasError) {
                      return Center(child: Text('Error loading data.'));
                    } else if (snapshot.hasData && !snapshot.data!.exists) {
                      return Center(child: Text('No user data found.'));
                    } else if (snapshot.hasData) {
                      final data =
                          snapshot.data!.data() as Map<String, dynamic>;
                      final username = data['username'] ?? 'No username';
                      final profileImageBase64 = data['profilePic'];

                      return Column(
                        children: [
                          GestureDetector(
                            onTap: () {
                              Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (context) =>
                                          AdminProfilePage()));
                            },
                            child: Container(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black
                                        .withOpacity(0.3), // Shadow color
                                    blurRadius: 10, // How soft the shadow looks
                                    spreadRadius: 2, // Size of shadow
                                    offset:
                                        Offset(4, 4), // Shadow position (X, Y)
                                  ),
                                ],
                              ),
                              padding: EdgeInsets.all(3),
                              child: CircleAvatar(
                                radius: 50,
                                backgroundColor: Colors.grey.shade300,
                                backgroundImage: profileImageBase64 != null &&
                                        profileImageBase64!.isNotEmpty
                                    ? NetworkImage(profileImageBase64!)
                                    : null,
                                child: profileImageBase64 == null ||
                                        profileImageBase64!.isEmpty
                                    ? Icon(Icons.person,
                                        size: 50, color: Colors.grey[700])
                                    : null,
                              ),
                            ),
                          ),
                          SizedBox(
                            height: 10,
                          ),
                          Text(
                            username,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                              color: kBackgroundColor,
                            ),
                          ),
                        ],
                      );
                    }
                    return Center(child: Text('No data found.'));
                  },
                ),
              ),
            ),
            ListTile(
              leading: Icon(Iconsax.home),
              title: Text("Home"),
              onTap: () {
                Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (context) => AdminNavigationPage()));
              },
            ),
            ListTile(
              leading: Icon(Iconsax.map),
              title: Text("Admin Trips"),
              onTap: () {
                Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (context) => AdminTripsPage()));
              },
            ),
            ListTile(
              leading: Icon(Iconsax.map),
              title: Text("Users Trips"),
              onTap: () {
                Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (context) => AdminSideUserTripPage()));
              },
            ),
            ListTile(
              leading: Icon(Iconsax.receipt_item),
              title: Text("Users Trip Reports"),
              onTap: () {
                Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (context) => UserTripReportsPage()));
              },
            ),
            ListTile(
              leading: Icon(Iconsax.receipt_add),
              title: Text("All Booked Trips"),
              onTap: () {
                Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (context) => AdminBookedTripsScreen()));
              },
            ),
            StreamBuilder<int>(
              stream: getPendingRequestsCount(),
              builder: (context, snapshot) {
                int requestCount = snapshot.data ?? 0;
                bool hasRequests = requestCount > 0;

                return ListTile(
                  leading: Stack(
                    children: [
                      Icon(Iconsax.user_add, size: 28), // Divider Icon
                      if (hasRequests) // Show red dot only if there are pending requests
                        Positioned(
                          right: 0,
                          top: 0,
                          child: Container(
                            padding: EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: Colors.red,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                  title: Text("Trip Create Request ${hasRequests ? '($requestCount)' : ''}"),
                  onTap: () {
                    Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (context) => AdminApproveTrips()));
                  },
                );
              },
            ),
            ListTile(
              leading: Icon(Iconsax.information),
              title: Text("About Us"),
              onTap: () {
                Navigator.push(context,
                    MaterialPageRoute(builder: (context) => AboutUsPage()));
              },
            ),
            ListTile(
              leading: Icon(Iconsax.logout),
              title: Text("LogOut"),
              onTap: () {
                showDialog(
                  context: context,
                  builder: (context) {
                    return Dialog(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15.0)),
                      backgroundColor: kBackgroundColor,
                      child: Padding(
                        padding: const EdgeInsets.all(20.0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Icon(Iconsax.logout, size: 50, color: Color(0xFF134277)),
                            SizedBox(height: 15),
                            Text(
                              'Confirm Logout',
                              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: Colors.black87),
                            ),
                            SizedBox(height: 10),
                            Text(
                              'Are you sure you want to log out?',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 16, color: Colors.black54),
                            ),
                            SizedBox(height: 20),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: Colors.black87,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8),
                                      side: BorderSide(color: Colors.grey),
                                    ),
                                  ),
                                  onPressed: () {
                                    Navigator.of(context).pop();
                                  },
                                  child: Text('Cancel'),
                                ),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Color(0xFF134277),
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                  onPressed: () async {
                                    await FirebaseAuth.instance.signOut();
                                    Navigator.pushReplacement(
                                      context,
                                      MaterialPageRoute(builder: (context) => TravelOnBoardingScreen()),
                                    );
                                  },
                                  child: Text('Log Out',style:TextStyle(color: CupertinoColors.white),),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
      body: SingleChildScrollView(
        // Wrap everything in a scrollable view
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              Card(
                color: CupertinoColors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                  side: BorderSide(color: Colors.grey, width: 1), // Black border added
                ),
                child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Text(
                        "Booking Summary",
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                      ),
                    ),
                    Divider(),
                    ListTile(
                      leading: Icon(Icons.today, color: Colors.blue),
                      title: Text("Today's Total"),
                      subtitle: Text("₹$todayTotal", style: TextStyle(fontSize: 20,fontWeight: FontWeight.w600,color: Colors.green)),
                    ),
                    ListTile(
                      leading: Icon(Icons.date_range, color: Colors.orange),
                      title: Text("Selected Date Total"),
                      subtitle: Text("₹$selectedDateTotal", style: TextStyle(fontSize: 20,fontWeight: FontWeight.w600,color: Colors.green)),
                      trailing: IconButton(
                        icon: Icon(Icons.calendar_today,color: Color(0xFF134277),),
                        onPressed: () => _selectDate(context),
                      ),
                    ),
                  ],
                ),
              ),
          ),
              SizedBox(height: 12),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      "Popular place",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w500,
                        color: Colors.black,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              //Popular trips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: StreamBuilder<List<Trip>>(
                  // Use correct type
                  stream: PopularTripService().fetchPopularTrips(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(
                          child:
                              CircularProgressIndicator()); // Show loading indicator
                    }

                    if (snapshot.hasError) {
                      return Center(
                          child:
                              Text("Error: ${snapshot.error}")); // Handle error
                    }

                    if (!snapshot.hasData || snapshot.data!.isEmpty) {
                      return const Center(
                          child: Text("No trips found.")); // Handle empty data
                    }

                    final adminTrips = snapshot.data!; // Get trip list

                    return Row(
                      children: adminTrips.map((trip) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 15),
                          child: GestureDetector(
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => PlaceDetailScreen(
                                    trip: trip, // Pass selected trip to the detail screen
                                  ),
                                ),
                              );
                            },
                            child: AdminSidePopularTripManage(
                              trip: trip, // Pass the trip to the widget
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ),
              const SizedBox(height: 5),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      "Recommendation for you",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w500,
                        color: Colors.black,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              //Recom trips
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4.0),
                child: StreamBuilder<List<Trip>>(
                  stream: RecommendationTripService().fetchRecommendationTrips(), // Fetch trips in real-time
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return Center(child: CircularProgressIndicator()); // Show loading indicator
                    }

                    if (snapshot.hasError) {
                      return Center(child: Text("Error loading trips: ${snapshot.error}"));
                    }

                    if (!snapshot.hasData || snapshot.data!.isEmpty) {
                      return Center(child: Text("No trips found.")); // Handle empty data
                    }

                    final trips = snapshot.data!; // Get the trip data

                    return SingleChildScrollView(  // Fix overflow issue
                      child: Column(
                        children: List.generate(
                          trips.length,
                              (index) {
                            final trip = trips[index]; // Get trip at this index
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 15),
                              child: GestureDetector(
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => PlaceDetailScreen(trip: trip),
                                    ),
                                  );
                                },
                                child: AdminSideRecomTripManage(
                                  trip: trip,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    );
                  },

                ),
              ),
            ]
          ),
        ),
      ),
    );
  }
}
