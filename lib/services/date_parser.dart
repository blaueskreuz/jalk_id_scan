/// Converts a two-digit year into a four-digit year using a dynamic pivot.
/// For example, in 2025, the pivot year is 25.
/// - A two-digit year of '10' will become 2010 (because 2025 > 2010).
/// - A two-digit year of '99' will become 1999 (because 2025 < 2099).
int getFullYear(int twoDigitYear) {
  
  // Get the last two digits of the current year.
  final int currentYearLastTwoDigits = DateTime.now().year % 100;

  // Set a dynamic pivot point. Subtracting 5 provides a safe buffer.
  final int pivot = currentYearLastTwoDigits;

  if (twoDigitYear <= pivot) {
    return twoDigitYear + 2000;
  } else {
    return twoDigitYear + 1900;
  }
}