/// Converts a two-digit year into a four-digit year using a dynamic pivot.
/// For example, in 2025, the pivot year is 20 (25 - 5).
/// - A two-digit year of '18' will become 2018.
/// - A two-digit year of '22' will become 1922.
int getFullYear(int twoDigitYear) {
  
  // Get the last two digits of the current year.
  final int currentYearLastTwoDigits = DateTime.now().year % 100;

  // Set a dynamic pivot point. Subtracting 5 provides a safe buffer.
  final int pivot = currentYearLastTwoDigits - 5;

  if (twoDigitYear <= pivot) {
    return twoDigitYear + 2000;
  } else {
    return twoDigitYear + 1900;
  }
}