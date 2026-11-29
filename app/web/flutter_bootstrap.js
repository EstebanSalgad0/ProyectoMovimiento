{{flutter_js}}
{{flutter_build_config}}

// Arranque de Flutter sin su service worker por defecto: ese worker solo se da
// de baja y recarga la página, y reemplazaría a web/sw.js, que es el que guarda
// la app y el modelo para usarlos sin conexión.
_flutter.loader.load();
