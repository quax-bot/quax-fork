/// Compares two ids of X, which grow with time.
int compareXIds(String a, String b) => a.length != b.length ? a.length.compareTo(b.length) : a.compareTo(b);
