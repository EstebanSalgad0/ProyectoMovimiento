// Guía de encuadre: antes de empezar, revisa cómo se ve la persona en la
// cámara y dice qué corregir (cortada, lejos, de lado, poca luz…).
//
// Las reglas son puras (sin Flutter) para poder probarlas con fotogramas.

import 'dart:math' as math;

import 'analizador.dart' show nombresGrupo;
import 'especificacion.dart';
import 'metricas.dart';
import 'puntos.dart';

/// En orden de prioridad: se muestra el primero que aplique.
enum TipoConsejo {
  sinPersona,
  cortadoAbajo,
  cortadoArriba,
  cortadoLado,
  faltanPartes,
  muyLejos,
  descentrado,
  girarDeCostado,
  ponerseDeFrente,
  pocaLuz,
  pocaClaridad,
}

class ConsejoEncuadre {
  final TipoConsejo tipo;
  final String titulo;
  final String detalle;

  /// Frase corta para la voz.
  final String voz;

  /// Impide empezar (no se puede analizar). Si es falso es una recomendación:
  /// se espera unos segundos a que la persona la corrija y luego se empieza.
  final bool bloquea;

  const ConsejoEncuadre(this.tipo, this.titulo, this.detalle, this.voz, {this.bloquea = false});
}

/// Umbrales de la guía (fracciones del tamaño de la imagen).
class ParametrosEncuadre {
  /// Alto mínimo de la persona en la imagen: de pie con las piernas a la
  /// vista, y sentada o cuando solo importan tronco y brazos.
  final double altoMinimoCuerpoCompleto;
  final double altoMinimoTronco;

  /// Margen desde el borde a partir del cual un punto se considera cortado.
  final double margenBorde;

  /// Distancia máxima del centro de la persona al centro de la imagen.
  final double desvioCentroMaximo;

  /// Brillo medio mínimo (0–1) y visibilidad media mínima de los puntos.
  final double luzMinima;
  final double claridadMinima;

  const ParametrosEncuadre({
    this.altoMinimoCuerpoCompleto = 0.40,
    this.altoMinimoTronco = 0.28,
    this.margenBorde = 0.02,
    this.desvioCentroMaximo = 0.28,
    this.luzMinima = 0.22,
    this.claridadMinima = 0.65,
  });
}

String _unir(List<String> partes) {
  if (partes.length <= 1) return partes.join();
  return '${partes.sublist(0, partes.length - 1).join(', ')} y ${partes.last}';
}

bool _conocido(Punto p) => !(p.x == 0 && p.y == 0 && p.v == 0);

/// Consejos para un cuadro. [luz] es el brillo medio de la imagen (0–1), si se
/// conoce. Devuelve una lista vacía si el encuadre está bien.
List<ConsejoEncuadre> evaluarEncuadre({
  required Fotograma fotograma,
  required double ancho,
  required double alto,
  required EjercicioSpec ejercicio,
  required ParametrosGlobales globales,
  double? luz,
  ParametrosEncuadre p = const ParametrosEncuadre(),
}) {
  final consejos = <ConsejoEncuadre>[];
  final luzBaja = luz != null && luz < p.luzMinima;
  final consejoLuz = ConsejoEncuadre(
    TipoConsejo.pocaLuz,
    'Falta luz',
    'Enciende una luz o ponte frente a una ventana (no de espaldas a ella).',
    'Falta luz',
  );

  final img = fotograma.imagen;
  if (img == null || ancho <= 0 || alto <= 0) {
    consejos.add(
      const ConsejoEncuadre(
        TipoConsejo.sinPersona,
        'No te vemos',
        'Ponte frente a la cámara, con todo el cuerpo a la vista.',
        'Ponte frente a la cámara',
        bloquea: true,
      ),
    );
    if (luzBaja) consejos.add(consejoLuz);
    return consejos;
  }

  final vmin = globales.visibilidadMinima;
  final faltantes = gruposFaltantes(fotograma, vmin, ejercicio.puntosRequeridos);

  // ¿Dónde quedaron los puntos? MediaPipe estima su posición aunque estén fuera
  // de la imagen. Se revisan los grupos que faltan (cerca del borde) y también
  // los visibles que ya salieron de la imagen: el navegador conserva la
  // confianza de un punto hasta un 5 % fuera del borde.
  final margenX = ancho * p.margenBorde, margenY = alto * p.margenBorde;
  var abajo = false, arriba = false, lado = false;
  final cortados = <String>{};
  for (final g in ejercicio.puntosRequeridos) {
    final falta = faltantes.contains(g);
    final mx = falta ? margenX : 0.0, my = falta ? margenY : 0.0;
    for (final i in gruposPuntos[g] ?? const <int>[]) {
      final q = img[i];
      if (!_conocido(q) || (!falta && q.v < vmin)) continue;
      var fuera = false;
      if (q.y > alto - my) abajo = fuera = true;
      if (q.y < my) arriba = fuera = true;
      if (q.x < mx || q.x > ancho - mx) lado = fuera = true;
      if (fuera) cortados.add(g);
    }
  }
  final piernas = cortados.any((g) => g == 'rodillas' || g == 'tobillos');
  if (abajo) {
    consejos.add(
      ConsejoEncuadre(
        TipoConsejo.cortadoAbajo,
        piernas ? 'Se te cortan las piernas' : 'Se te corta la parte de abajo',
        'Aléjate un poco o inclina la cámara hacia abajo.',
        'Aléjate un poco',
        bloquea: true,
      ),
    );
  }
  if (arriba) {
    consejos.add(
      const ConsejoEncuadre(
        TipoConsejo.cortadoArriba,
        'Se te corta la parte de arriba',
        'Aléjate un poco o inclina la cámara hacia arriba.',
        'Aléjate un poco',
        bloquea: true,
      ),
    );
  }
  if (lado) {
    consejos.add(
      const ConsejoEncuadre(
        TipoConsejo.cortadoLado,
        'Estás muy al borde',
        'Muévete hacia el centro de la imagen.',
        'Muévete al centro',
        bloquea: true,
      ),
    );
  }
  final cortado = abajo || arriba || lado;
  if (faltantes.isNotEmpty && !cortado) {
    consejos.add(
      ConsejoEncuadre(
        TipoConsejo.faltanPartes,
        'No se ven ${_unir([for (final g in faltantes) nombresGrupo[g] ?? g])}',
        'Revisa que nada las tape y que se vea todo tu cuerpo.',
        'Aléjate un poco de la cámara',
        bloquea: true,
      ),
    );
  }

  // Tamaño y posición de la persona (puntos visibles).
  final visibles = [
    for (final q in img)
      if (q.v >= vmin) q,
  ];
  if (visibles.length >= 4 && faltantes.isEmpty && !cortado) {
    final ys = visibles.map((q) => q.y), xs = visibles.map((q) => q.x);
    final altoPersona = (ys.reduce(math.max) - ys.reduce(math.min)) / alto;
    final dePieConPiernas = ejercicio.posicion != 'sentado' && ejercicio.puntosRequeridos.contains('tobillos');
    final minimo = dePieConPiernas ? p.altoMinimoCuerpoCompleto : p.altoMinimoTronco;
    if (altoPersona < minimo) {
      consejos.add(
        const ConsejoEncuadre(
          TipoConsejo.muyLejos,
          'Estás muy lejos',
          'Acércate un poco a la cámara: así se miden mejor tus articulaciones.',
          'Acércate un poco',
        ),
      );
    }
    final centroX = (xs.reduce(math.max) + xs.reduce(math.min)) / 2 / ancho;
    if ((centroX - 0.5).abs() > p.desvioCentroMaximo) {
      consejos.add(
        const ConsejoEncuadre(
          TipoConsejo.descentrado,
          'Muévete al centro',
          'Quedas muy a un lado de la imagen.',
          'Muévete al centro',
        ),
      );
    }

    final vista = detectarVista(fotograma, vmin, globales.umbralFrontal, globales.umbralLateral);
    if (ejercicio.vistaRecomendada == vistaLateral && vista == vistaFrontal) {
      consejos.add(
        const ConsejoEncuadre(
          TipoConsejo.girarDeCostado,
          'Gírate de costado',
          'Este ejercicio se evalúa mejor de costado: así se ven la profundidad y la postura del tronco.',
          'Gírate de costado',
        ),
      );
    } else if (ejercicio.vistaRecomendada == vistaFrontal && vista == vistaLateral) {
      consejos.add(
        const ConsejoEncuadre(
          TipoConsejo.ponerseDeFrente,
          'Ponte de frente',
          'Este ejercicio se evalúa mejor de frente a la cámara.',
          'Ponte de frente a la cámara',
        ),
      );
    }

    // Puntos requeridos con poca confianza: luz pobre, contraluz o poco contraste.
    // Por grupo se toma el lado mejor visto: de costado, el lado lejano queda
    // tapado por el cuerpo y eso es normal, no falta de luz.
    final porGrupo = [
      for (final g in ejercicio.puntosRequeridos)
        (gruposPuntos[g] ?? const <int>[]).map((i) => img[i].v).fold<double>(0, math.max),
    ];
    final claridad = porGrupo.isEmpty ? 1.0 : porGrupo.reduce((a, b) => a + b) / porGrupo.length;
    if (luzBaja) {
      consejos.add(consejoLuz);
    } else if (claridad < p.claridadMinima) {
      consejos.add(
        const ConsejoEncuadre(
          TipoConsejo.pocaClaridad,
          'No te vemos con claridad',
          'Mejora la luz, evita el contraluz o usa ropa que contraste con el fondo.',
          'Mejora la luz',
        ),
      );
    }
  } else if (luzBaja) {
    consejos.add(consejoLuz);
  }

  consejos.sort((a, b) => a.tipo.index.compareTo(b.tipo.index));
  return consejos;
}

/// Suaviza los consejos en el tiempo: uno se muestra solo si aparece en la
/// mitad o más de los últimos cuadros, para que el mensaje no parpadee.
class GuiaEncuadre {
  final int ventana;
  final List<Set<TipoConsejo>> _historial = [];
  final Map<TipoConsejo, ConsejoEncuadre> _ultimos = {};

  GuiaEncuadre({this.ventana = 12});

  void reiniciar() {
    _historial.clear();
    _ultimos.clear();
  }

  void agregar(List<ConsejoEncuadre> consejos) {
    _historial.add({for (final c in consejos) c.tipo});
    if (_historial.length > ventana) _historial.removeAt(0);
    for (final c in consejos) {
      _ultimos[c.tipo] = c;
    }
  }

  /// El consejo más importante que se mantiene en el tiempo, o null.
  ConsejoEncuadre? get consejo {
    if (_historial.length < 4) return null;
    final necesarios = (_historial.length / 2).ceil();
    for (final tipo in TipoConsejo.values) {
      final veces = _historial.where((s) => s.contains(tipo)).length;
      if (veces >= necesarios) return _ultimos[tipo];
    }
    return null;
  }
}
