# Adaptar los cambios de Tinycast Mati a una Beta nueva

Trabajas sin supervisión, en una copia de trabajo de Tinycast (la carpeta actual), en la rama
`mati-candidata`. Esa rama es una Beta oficial de Tinycast más los cambios locales del usuario,
descritos en `mati/CAMBIOS.md`. Hay que llevar esos cambios a la Beta nueva indicada al final,
porque `mati/actualizar.sh` no pudo hacerlo solo. Nadie va a responder preguntas: decide tú
siguiendo estas reglas, o detente.

## Pasos

1. Lee `mati/CAMBIOS.md` entero. Lo que hay que conservar es el comportamiento que describe.
2. Mira el problema indicado al final.
   - **Conflicto**: la rama todavía está sobre la base anterior. Ejecuta
     `git rebase --onto <Beta nueva> <base anterior> mati-candidata`. En cada conflicto, conserva
     todo lo nuevo de la Beta y vuelve a aplicar encima el comportamiento local de `CAMBIOS.md`.
     Después `git add` de los archivos resueltos y `git rebase --continue`.
   - **Compilación o pruebas**: la rama ya está sobre la Beta nueva, pero el código local ya no
     encaja con ella (un tipo, una función o un archivo cambió o se movió). Corrige el código
     local para que haga lo mismo con la API nueva y haz commit:
     `git commit -am "Tinycast Mati: adapta <cambio> a <Beta nueva>"`.
   - Si falla la compilación entera por un ajuste del proyecto, compara
     `.github/workflows/mati.yml` con `.github/workflows/release.yml` de la Beta nueva: el primero
     copia los ajustes del segundo, salvo la firma y iCloud.
3. Con todo en commits, comprueba con `./mati/actualizar.sh --compilar-aqui`, exactamente así y en
   primer plano. Compila y prueba tu commit en GitHub, y tarda unos 15 minutos. Repite el paso 2
   hasta que termine sin errores, con un máximo de cuatro intentos.
4. Si los archivos o los puntos de enganche de un cambio cambiaron, actualiza su sección de
   `mati/CAMBIOS.md` en el mismo commit.
5. Termina con el árbol limpio: todo en commits, sin rebase a medias (`git status` limpio).

## Reglas

- Toca lo mínimo. No reescribas ni reformatees código de la Beta que no hace falta tocar.
- Cada bloque propio lleva el comentario `Tinycast Mati`. Sigue las normas de `AGENTS.md`.
- Si la Beta ya hace exactamente lo que hace un cambio local, quita ese cambio y anótalo en
  `mati/CAMBIOS.md`. Si solo se parece, conserva el comportamiento local.
- No cambies el bundle id, la firma, los entitlements, la versión ni el proyecto de Xcode, y no
  añadas a `mati.yml` permisos, secretos ni pasos que descarguen nada.
- No hagas `git push`, no cambies remotos, no borres ramas ni etiquetas, y no toques nada fuera
  de esta carpeta.
- Si no puedes conservar un comportamiento sin inventar uno nuevo, no fuerces una solución. Deja
  la rama como esté y termina explicando en dos o tres frases qué cambió en la Beta y qué
  propondrías. El script avisará al usuario y seguirá con la versión instalada.
