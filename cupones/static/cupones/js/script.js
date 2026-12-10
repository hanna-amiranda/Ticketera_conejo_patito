/* ========================= */
/* CONTADOR EN TIEMPO REAL */
/* ========================= */

const startDate = new Date("2025-08-01T12:15:00");

function updateCounter() {

    const now = new Date();
    const difference = now - startDate;

    // TIEMPOS
    const days = Math.floor(
        difference / (1000 * 60 * 60 * 24)
    );

    const hours = Math.floor(
        (difference / (1000 * 60 * 60)) % 24
    );

    const minutes = Math.floor(
        (difference / (1000 * 60)) % 60
    );

    const seconds = Math.floor(
        (difference / 1000) % 60
    );

    // MOSTRAR
    document.getElementById("days-counter").innerHTML =
        `
        ${days} d
        ${hours} h
        ${minutes} m
        ${seconds} s
    `;
}

// Actualizar cada segundo
setInterval(updateCounter, 1000);

// Ejecutar al iniciar
updateCounter();

/* ========================= */
/* LLUVIA DE CORAZONES */
/* ========================= */

function createHeart() {

    const heart = document.createElement("div");

    heart.classList.add("heart");

    heart.innerHTML = "💜";

    heart.style.left = Math.random() * 100 + "vw";

    heart.style.fontSize =
        Math.random() * 20 + 15 + "px";

    document.body.appendChild(heart);

    setTimeout(() => {
        heart.remove();
    }, 4000);
}

/* Corazones automáticos */
setInterval(createHeart, 700);

/* ========================= */
/* MODAL CATÁLOGO DE CUPONES */
/* ========================= */

const modalCatalogo = document.getElementById("modal-cupones");
const botonAbrirCatalogo = document.getElementById("abrir-catalogo");

if (modalCatalogo && botonAbrirCatalogo) {

    let focoAnterior = null;

    const abrirCatalogo = () => {
        focoAnterior = document.activeElement;
        modalCatalogo.hidden = false;
        modalCatalogo.classList.add("is-open");
        document.body.classList.add("modal-abierto");

        const cerrar = modalCatalogo.querySelector(".modal-cupones__close");
        if (cerrar) {
            cerrar.focus();
        }
    };

    const cerrarCatalogo = () => {
        if (modalCatalogo.hidden) {
            return;
        }

        modalCatalogo.hidden = true;
        modalCatalogo.classList.remove("is-open");
        document.body.classList.remove("modal-abierto");

        if (focoAnterior && typeof focoAnterior.focus === "function") {
            focoAnterior.focus();
        }
    };

    botonAbrirCatalogo.addEventListener("click", abrirCatalogo);

    // Cerrar con la X o al hacer clic fuera del panel (sobre el overlay).
    modalCatalogo.querySelectorAll("[data-cerrar-modal]").forEach((elemento) => {
        elemento.addEventListener("click", cerrarCatalogo);
    });

    // Cerrar con la tecla Esc.
    document.addEventListener("keydown", (event) => {
        if (event.key === "Escape" && !modalCatalogo.hidden) {
            cerrarCatalogo();
        }
    });
}

/* ========================= */
/* BOTONES DE CUPONES */
/* ========================= */

const buttons = document.querySelectorAll(".redeem-btn");

buttons.forEach(button => {

    button.addEventListener("click", (event) => {

        // 1. Preguntamos primero (sin frenar nada todavía)
        const confirmacion = confirm("¿Estás seguro de que deseas canjear este cupón?");

        if (confirmacion) {
            // SI CORRE EL CANJE:
            button.innerText = "Ya fue canjeado 💕";
            button.style.background = "#BDBDBD";
            button.disabled = true;

            /* Explosión de corazones */
            for (let i = 0; i < 15; i++) {
                createHeart();
            }

            // NO ponemos preventDefault aquí. 
            // El navegador continuará y mandará los datos a Supabase de forma nativa.

        } else {
            // SI CANCELA:
            // Aquí sí frenamos el envío a Supabase y evitamos que se recargue la página.
            event.preventDefault();
        }

    });

});