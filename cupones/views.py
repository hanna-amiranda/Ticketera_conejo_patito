import uuid
from urllib.parse import quote

from django.conf import settings
from django.contrib.auth.decorators import login_required  # 🔑 ¡El candado de Django!
from django.core.exceptions import ImproperlyConfigured
from django.db.models import Count, Max
from django.shortcuts import get_object_or_404, redirect, render
from django.utils import timezone

from supabase import Client, create_client

from .forms import RecuerdoForm
from .models import Cupon, Recuerdo

# Configuración de Supabase: solo se usa desde el servidor.
# Se prefiere la service role key para Storage; la anon key no se expone al navegador.
SUPABASE_URL = settings.SUPABASE_URL
SUPABASE_KEY = settings.SUPABASE_SERVICE_ROLE_KEY or settings.SUPABASE_KEY
SUPABASE_BUCKET = settings.SUPABASE_STORAGE_BUCKET


def _supabase_client() -> Client:
    if not SUPABASE_URL or not SUPABASE_KEY:
        raise ImproperlyConfigured(
            "Faltan SUPABASE_URL y SUPABASE_SERVICE_ROLE_KEY (o SUPABASE_KEY) "
            "en las variables de entorno."
        )
    return create_client(SUPABASE_URL, SUPABASE_KEY)


@login_required  # 🔒 Obliga a loguearse para ver la app
def index(request):
    cupones = Cupon.objects.filter(disponible=True)
    # 🎟️ ¡Ordenados por fecha de canje! (El menos '-' hace que el más reciente salga primero)
    historial = Cupon.objects.filter(disponible=False).order_by('-fecha_canje')
    # 🌸 Risas compartidas: del recuerdo más reciente al más antiguo.
    recuerdos = Recuerdo.objects.all().order_by('-fecha')
    # 📚 Catálogo completo para el modal "Explorar Cupones": sin filtros ni límites.
    todos_los_cupones = Cupon.objects.all().order_by('id')

    # 📊 Evaluación de uso: ranking de cupones más canjeados.
    # Se agrupa por título para agrupar cupones repetidos y se toma su último canje.
    ranking_cupones = list(
        historial.values('titulo')
        .annotate(
            total_canjes=Count('id'),
            ultima_fecha=Max('fecha_canje'),
        )
        .order_by('-total_canjes', '-ultima_fecha', 'titulo')
    )

    max_canjes = ranking_cupones[0]['total_canjes'] if ranking_cupones else 0
    for item in ranking_cupones:
        # Ancho relativo de la barra respecto al cupón más usado.
        item['porcentaje'] = (
            round(item['total_canjes'] * 100 / max_canjes) if max_canjes else 0
        )

    estadisticas = {
        'ranking': ranking_cupones,
        'favorito': ranking_cupones[0]['titulo'] if ranking_cupones else None,
        'total_canjes': sum(item['total_canjes'] for item in ranking_cupones),
        'cupones_distintos': len(ranking_cupones),
    }

    return render(request, 'cupones/index.html', {
        'cupones': cupones,
        'historial': historial,
        'recuerdos': recuerdos,
        'todos_los_cupones': todos_los_cupones,
        'estadisticas': estadisticas,
    })


@login_required
def canjear_cupon(request, cupon_id):
    cupon = get_object_or_404(Cupon, id=cupon_id)
    cupon.disponible = False
    cupon.fecha_canje = timezone.now()
    cupon.save()

    return redirect('index')


@login_required
def crear_recuerdo(request):
    if request.method == 'POST':
        form = RecuerdoForm(request.POST, request.FILES)

        if form.is_valid():
            recuerdo = form.save(commit=False)
            foto_fisica = request.FILES.get('imagen')

            if foto_fisica:
                supabase = _supabase_client()
                extension = foto_fisica.name.rsplit('.', 1)[-1].lower()
                nombre_unico = f"foto_{uuid.uuid4()}.{extension}"

                supabase.storage.from_(SUPABASE_BUCKET).upload(
                    file=foto_fisica.read(),
                    path=nombre_unico,
                    file_options={"content-type": foto_fisica.content_type}
                )

                url_magica = (
                    f"{SUPABASE_URL.rstrip('/')}/storage/v1/object/public/"
                    f"{SUPABASE_BUCKET}/{quote(nombre_unico)}"
                )
                recuerdo.imagen = url_magica

            recuerdo.save()
            return redirect('lista_recuerdos')
    else:
        form = RecuerdoForm()

    return render(request, 'cupones/crear_recuerdo.html', {
        'form': form
    })


@login_required
def lista_recuerdos(request):
    # 🌸 Del recuerdo más reciente al más antiguo (orden cronológico inverso).
    recuerdos = Recuerdo.objects.all().order_by('-fecha')
    return render(request, 'cupones/lista_recuerdos.html', {
        'recuerdos': recuerdos
    })


@login_required
def detalle_recuerdo(request, id):
    # 👇 ¡Aquí está el arreglo del error NameError que tenías antes!
    recuerdo = get_object_or_404(Recuerdo, id=id)

    return render(request, 'cupones/detalle_recuerdo.html', {
        'recuerdo': recuerdo
    })
