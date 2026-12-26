enum WeatherSource {
  fusion('fusion', '多源融合（推荐）'),
  xiaomi('xiaomi', '小米天气', weight: 100),
  weatherCn('weathercn', '中国天气网', weight: 80),
  openMeteo('openmeteo', 'Open-Meteo', model: 'best_match', weight: 85),

  // Keep explicitly selected Open-Meteo models on existing installations.
  cma('cma_grapes_global', 'CMA GRAPES', model: 'cma_grapes_global'),
  ecmwf('ecmwf_ifs025', 'ECMWF IFS', model: 'ecmwf_ifs025'),
  gfs('gfs_seamless', 'NOAA GFS', model: 'gfs_seamless');

  const WeatherSource(this.key, this.label, {this.model, this.weight = 0});
  final String key, label;
  final String? model;
  final int weight;
  bool get needsDistrict => model == null;
  bool get usesOpenMeteo => !needsDistrict || this == fusion;
  Iterable<WeatherSource> get options =>
      values.where((s) => s == this || s.weight > 0 || s == fusion);
  static WeatherSource read(Object? key) =>
      values.firstWhere((s) => s.key == key, orElse: () => openMeteo);
}
