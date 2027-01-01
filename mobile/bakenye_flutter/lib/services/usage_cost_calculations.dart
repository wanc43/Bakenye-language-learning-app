class UsageCostCalculations {
  const UsageCostCalculations._();

  static double monthlyRecurring(double supabaseEstimate, double otherRecurring) =>
      supabaseEstimate + otherRecurring;

  static double annualRecurring(double monthlyRecurring) =>
      monthlyRecurring * 12;

  static double pendingOneTimeFees({
    required bool playRegistered,
    required double playFee,
    required bool microsoftStoreRegistered,
    required double microsoftStoreFee,
  }) =>
      (playRegistered ? 0 : playFee) +
      (microsoftStoreRegistered ? 0 : microsoftStoreFee);

  static bool canAccessDashboard({required String? role, required String? status}) =>
      role == 'super_admin' && status == 'active';

  static bool overBudgetThreshold(double amount, double budget, double thresholdPercent) =>
      budget > 0 && amount >= budget * thresholdPercent / 100;
}
