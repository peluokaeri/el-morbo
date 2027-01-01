/* FiltroRuido: saca el ruido de fondo del micrófono con RNNoise (Xiph, licencia BSD).
 * Una sola clase para Godot, sin godot-cpp: limpiar(buf, frecuencia) recibe lo que entró por el
 * micrófono y devuelve lo mismo sin ruido, a 48 kHz y de a bloques de 10 ms (lo que no completa un
 * bloque queda para la próxima). Se compila con compilar.sh. */
#include <stdlib.h>
#include <string.h>
#include <xmmintrin.h>
#include "gdextension_interface.h"
#include "rnnoise.h"

#define BLOQUE 480
#define HZ 48000.0
#ifdef _WIN32
#define EXPORTAR __declspec(dllexport)
#else
#define EXPORTAR __attribute__((visibility("default")))
#endif

typedef struct { uint64_t x[1]; } Nombre;      /* StringName */
typedef struct { uint64_t x[2]; } Texto;       /* String, con lugar de sobra */
typedef struct { uint64_t x[2]; } Paquete;     /* PackedVector2Array */
typedef struct { float x, y; } Vec2;

typedef struct {
	DenoiseState *st;
	float entra[BLOQUE];
	int n;
	double fase, suma, previa;
	int saltear;    /* el primer bloque después de reiniciar sale con basura: va en silencio */
} Filtro;

static GDExtensionClassLibraryPtr lib;
static GDExtensionInterfaceStringNameNewWithLatin1Chars nombre_nuevo;
static GDExtensionInterfaceStringNewWithLatin1Chars texto_nuevo;
static GDExtensionInterfaceClassdbConstructObject2 construir;
static GDExtensionInterfaceObjectSetInstance poner_instancia;
static GDExtensionInterfaceClassdbRegisterExtensionClass4 registrar_clase;
static GDExtensionInterfaceClassdbRegisterExtensionClassMethod registrar_metodo;
static GDExtensionInterfaceClassdbUnregisterExtensionClass borrar_clase;
static GDExtensionInterfacePackedVector2ArrayOperatorIndex celda;
static GDExtensionInterfacePackedVector2ArrayOperatorIndexConst celda_const;
static GDExtensionInterfaceVariantNewNil variante_nil;
static GDExtensionVariantFromTypeConstructorFunc a_variante;
static GDExtensionTypeFromVariantConstructorFunc de_variante, de_variante_float;
static GDExtensionPtrConstructor paquete_nuevo;
static GDExtensionPtrDestructor paquete_borrar;
static GDExtensionPtrBuiltInMethod paquete_size, paquete_resize;
static Nombre n_clase, n_padre, n_limpiar, n_reiniciar, n_buf, n_hz, n_nada;
static Texto t_nada;

static void reiniciar(Filtro *f) {
	rnnoise_init(f->st, NULL);
	f->n = 0;
	f->fase = f->suma = f->previa = 0.0;
	f->saltear = 1;
}

/* Junta una muestra a 48 kHz; cada 480 limpia el bloque. Devuelve cuántas escribió. */
static int meter(Filtro *f, float x, Vec2 *sal) {
	float sale[BLOQUE];
	int i;
	if (!(x > -4.0f && x < 4.0f)) x = 0.0f;    /* NaN o infinito: dejaría muda a la red para siempre */
	f->entra[f->n++] = x * 32768.0f;
	if (f->n < BLOQUE) return 0;
	f->n = 0;
	rnnoise_process_frame(f->st, sale, f->entra);
	for (i = 0; i < BLOQUE; i++) {
		float v = f->saltear ? 0.0f : sale[i] / 32768.0f;
		sal[i].x = sal[i].y = v;
	}
	f->saltear = 0;
	return BLOQUE;
}

static void limpiar(Filtro *f, const Paquete *buf, double hz, Paquete *r) {
	GDExtensionInt n = 0, i, tope, sal_n = 0, res = 0;
	GDExtensionConstTypePtr arg[1];
	const Vec2 *e;
	Vec2 *s;
	unsigned csr;
	paquete_size((void *)buf, NULL, &n, 0);
	if (n <= 0 || !(hz >= 4000.0 && hz <= 768000.0)) return;
	tope = (GDExtensionInt)(n * HZ / hz) + BLOQUE + 2;
	arg[0] = &tope;
	paquete_resize(r, arg, &res, 1);
	e = (const Vec2 *)celda_const(buf, 0);
	s = (Vec2 *)celda(r, 0);
	if (!e || !s) return;
	/* Con silencio total los números se vuelven tan chicos que la CPU los calcula 10 veces más lento */
	csr = _mm_getcsr();
	_mm_setcsr(csr | 0x8040);
	for (i = 0; i < n; i++) {
		double x = (e[i].x + e[i].y) * 0.5;
		if (hz == HZ) {
			sal_n += meter(f, (float)x, s + sal_n);
		} else if (hz > HZ) {                  /* baja: promedio exacto */
			double paso = hz / HZ;
			if (f->fase + 1.0 < paso) {
				f->fase += 1.0; f->suma += x;
			} else {
				double parte = paso - f->fase;
				sal_n += meter(f, (float)((f->suma + x * parte) / paso), s + sal_n);
				f->fase = 1.0 - parte; f->suma = x * f->fase;
			}
		} else {                               /* sube: recta entre una muestra y la otra */
			double paso = hz / HZ;
			while (f->fase < 1.0) {
				sal_n += meter(f, (float)(f->previa + (x - f->previa) * f->fase), s + sal_n);
				f->fase += paso;
			}
			f->fase -= 1.0; f->previa = x;
		}
	}
	_mm_setcsr(csr);
	arg[0] = &sal_n;
	paquete_resize(r, arg, &res, 1);
}

/* --- Conexión con Godot --- */

static void limpiar_ptr(void *u, GDExtensionClassInstancePtr p, const GDExtensionConstTypePtr *a, GDExtensionTypePtr r) {
	Paquete nuevo, viejo;
	(void)u;
	paquete_nuevo(&nuevo, NULL);
	limpiar((Filtro *)p, (const Paquete *)a[0], *(const double *)a[1], &nuevo);
	memcpy(&viejo, r, sizeof viejo);          /* r ya es un array armado: se cambia por el nuevo */
	memcpy(r, &nuevo, sizeof nuevo);
	paquete_borrar(&viejo);
}

static void limpiar_var(void *u, GDExtensionClassInstancePtr p, const GDExtensionConstVariantPtr *a, GDExtensionInt n, GDExtensionVariantPtr r, GDExtensionCallError *err) {
	Paquete buf, sal;
	double hz = 0.0;
	(void)u;
	if (n != 2) {
		err->error = n < 2 ? GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS : GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS;
		err->expected = 2;
		return;
	}
	de_variante(&buf, (GDExtensionVariantPtr)a[0]);
	de_variante_float(&hz, (GDExtensionVariantPtr)a[1]);
	paquete_nuevo(&sal, NULL);
	limpiar((Filtro *)p, &buf, hz, &sal);
	a_variante(r, &sal);
	paquete_borrar(&sal);
	paquete_borrar(&buf);
	err->error = GDEXTENSION_CALL_OK;
}

static void reiniciar_ptr(void *u, GDExtensionClassInstancePtr p, const GDExtensionConstTypePtr *a, GDExtensionTypePtr r) {
	(void)u; (void)a; (void)r;
	reiniciar((Filtro *)p);
}

static void reiniciar_var(void *u, GDExtensionClassInstancePtr p, const GDExtensionConstVariantPtr *a, GDExtensionInt n, GDExtensionVariantPtr r, GDExtensionCallError *err) {
	(void)u; (void)a; (void)n;
	reiniciar((Filtro *)p);
	variante_nil(r);
	err->error = GDEXTENSION_CALL_OK;
}

static GDExtensionObjectPtr crear(void *u, GDExtensionBool avisar) {
	GDExtensionObjectPtr o = construir(&n_padre);
	Filtro *f = calloc(1, sizeof *f);
	(void)u; (void)avisar;
	f->st = rnnoise_create(NULL);
	reiniciar(f);
	poner_instancia(o, &n_clase, f);
	return o;
}

static void liberar(void *u, GDExtensionClassInstancePtr p) {
	(void)u;
	if (!p) return;
	rnnoise_destroy(((Filtro *)p)->st);
	free(p);
}

static GDExtensionPropertyInfo dato(GDExtensionVariantType t, Nombre *n) {
	GDExtensionPropertyInfo i = {0};
	i.type = t; i.name = n; i.class_name = &n_nada; i.hint_string = &t_nada; i.usage = 6;
	return i;
}

static void iniciar(void *u, GDExtensionInitializationLevel nivel) {
	GDExtensionClassCreationInfo4 c = {0};
	GDExtensionClassMethodInfo m = {0};
	GDExtensionPropertyInfo args[2], ret;
	GDExtensionClassMethodArgumentMetadata meta[2] = {0};
	(void)u;
	if (nivel != GDEXTENSION_INITIALIZATION_SCENE) return;
	nombre_nuevo(&n_clase, "FiltroRuido", 0);
	nombre_nuevo(&n_padre, "RefCounted", 0);
	nombre_nuevo(&n_limpiar, "limpiar", 0);
	nombre_nuevo(&n_reiniciar, "reiniciar", 0);
	nombre_nuevo(&n_buf, "buf", 0);
	nombre_nuevo(&n_hz, "frecuencia", 0);
	nombre_nuevo(&n_nada, "", 0);
	texto_nuevo(&t_nada, "");
	c.is_exposed = 1;
	c.create_instance_func = crear;
	c.free_instance_func = liberar;
	registrar_clase(lib, &n_clase, &n_padre, &c);
	m.name = &n_reiniciar;
	m.call_func = reiniciar_var; m.ptrcall_func = reiniciar_ptr;
	m.method_flags = GDEXTENSION_METHOD_FLAGS_DEFAULT;
	registrar_metodo(lib, &n_clase, &m);
	args[0] = dato(GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR2_ARRAY, &n_buf);
	args[1] = dato(GDEXTENSION_VARIANT_TYPE_FLOAT, &n_hz);
	ret = dato(GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR2_ARRAY, &n_nada);
	m.name = &n_limpiar;
	m.call_func = limpiar_var; m.ptrcall_func = limpiar_ptr;
	m.has_return_value = 1; m.return_value_info = &ret;
	m.argument_count = 2; m.arguments_info = args; m.arguments_metadata = meta;
	registrar_metodo(lib, &n_clase, &m);
}

static void terminar(void *u, GDExtensionInitializationLevel nivel) {
	(void)u;
	if (nivel == GDEXTENSION_INITIALIZATION_SCENE) borrar_clase(lib, &n_clase);
}

EXPORTAR GDExtensionBool filtro_ruido_init(GDExtensionInterfaceGetProcAddress dame, GDExtensionClassLibraryPtr l, GDExtensionInitialization *ini) {
	const GDExtensionVariantType V2 = GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR2_ARRAY;
	GDExtensionInterfaceVariantGetPtrBuiltinMethod metodo;
	Nombre n;
	lib = l;
#define DAME(var, nom) if (!(*(GDExtensionInterfaceFunctionPtr *)&(var) = dame(nom))) return 0
	GDExtensionInterfaceGetVariantFromTypeConstructor de_tipo;
	GDExtensionInterfaceGetVariantToTypeConstructor a_tipo;
	GDExtensionInterfaceVariantGetPtrConstructor constructor;
	GDExtensionInterfaceVariantGetPtrDestructor destructor;
	DAME(nombre_nuevo, "string_name_new_with_latin1_chars");
	DAME(texto_nuevo, "string_new_with_latin1_chars");
	DAME(construir, "classdb_construct_object2");
	DAME(poner_instancia, "object_set_instance");
	DAME(registrar_clase, "classdb_register_extension_class4");
	DAME(registrar_metodo, "classdb_register_extension_class_method");
	DAME(borrar_clase, "classdb_unregister_extension_class");
	DAME(celda, "packed_vector2_array_operator_index");
	DAME(celda_const, "packed_vector2_array_operator_index_const");
	DAME(variante_nil, "variant_new_nil");
	DAME(de_tipo, "get_variant_from_type_constructor");
	DAME(a_tipo, "get_variant_to_type_constructor");
	DAME(constructor, "variant_get_ptr_constructor");
	DAME(destructor, "variant_get_ptr_destructor");
	DAME(metodo, "variant_get_ptr_builtin_method");
	a_variante = de_tipo(V2);
	de_variante = a_tipo(V2);
	de_variante_float = a_tipo(GDEXTENSION_VARIANT_TYPE_FLOAT);
	paquete_nuevo = constructor(V2, 0);
	paquete_borrar = destructor(V2);
	nombre_nuevo(&n, "size", 0);
	paquete_size = metodo(V2, &n, 3173160232);
	nombre_nuevo(&n, "resize", 0);
	paquete_resize = metodo(V2, &n, 848867239);
	if (!paquete_size || !paquete_resize) return 0;
	ini->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
	ini->initialize = iniciar;
	ini->deinitialize = terminar;
	return 1;
}
