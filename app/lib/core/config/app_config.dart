/// Configuración general de la app.
class AppConfig {
  static const nombreApp = 'Movimiento';
  static const nombreCompleto = 'Proyecto Movimiento';
  static const lema = 'Análisis de movimiento con IA';
  static const version = '3.0.0';

  /// Commit compilado (la CI lo pasa con --dart-define=COMMIT=…).
  static const commit = String.fromEnvironment('COMMIT', defaultValue: 'local');

  /// Versión con el commit, para saber qué publicación generó cada evento.
  static String get versionCompleta =>
      commit == 'local' ? version : '$version+${commit.substring(0, commit.length < 7 ? commit.length : 7)}';

  static const nivelMadurez = 'Prototipo TRL 3–4';

  /// Duración máxima de un video grabado desde la app.
  static const duracionMaximaVideo = Duration(seconds: 60);

  /// Segundos de cuenta regresiva antes de empezar en tiempo real.
  static const cuentaRegresiva = 3;

  static const avisoMedico =
      'Esta app es un apoyo para la práctica de ejercicio. No reemplaza la evaluación de un profesional de la salud.';
}
