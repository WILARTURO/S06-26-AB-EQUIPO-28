# Limpieza de respaldos y credenciales

`api/backup.sql` contiene un volcado de base de datos versionado. El archivo y
cualquier copia `backup*.sql` deben quedar fuera del repositorio. `.gitignore`
evita nuevas inclusiones, pero no borra objetos de commits anteriores.

## Purga del historial

Coordina una ventana de mantenimiento, congela escrituras y avisa a todas las
personas que usan el repositorio: reescribir el historial obliga a resincronizar
clones y ramas. Ejecuta estos comandos en una copia espejo completa; no los
ejecutes desde el checkout de trabajo:

```bash
git clone --mirror https://github.com/WILARTURO/S06-26-AB-EQUIPO-28.git S06-26-AB-EQUIPO-28.git
cd S06-26-AB-EQUIPO-28.git
git filter-repo --force --path api/backup.sql --path backup.sql --invert-paths
git remote add origin https://github.com/WILARTURO/S06-26-AB-EQUIPO-28.git
git push --force --all origin
git push --force --tags origin
```

Los dos últimos comandos reescriben todas las ramas y etiquetas remotas y
requieren aprobación explícita del equipo y desactivar temporalmente reglas de
protección que impidan el force-push. Verifica las referencias y el acceso antes
de reanudar merges. Purga también forks, clones, cachés de CI, artefactos y
copias de seguridad; la reescritura no revoca copias ya descargadas.

## Rotación de secretos

- Rota inmediatamente contraseñas de base de datos y credenciales de cualquier
  servicio expuestas en el volcado; invalida sesiones y credenciales antiguas.
- Fuerza el restablecimiento de las contraseñas de usuarios cuyos hashes puedan
  estar expuestos. Un hash no se puede rotar: reemplázalo mediante un cambio de
  contraseña y comprueba que no se reutilice la contraseña filtrada.
- Rota `JWT_SECRET` para invalidar todos los tokens firmados previamente.
- Rota `OPENROUTER_API_KEY` y cualquier otra API key o secreto que aparezca en
  el respaldo.
- Cambia la contraseña inicial del administrador y elimina
  `APP_BOOTSTRAP_ADMIN_USERNAME` y `APP_BOOTSTRAP_ADMIN_PASSWORD` de Render.
- Comprueba los registros de acceso y conserva evidencia de la rotación sin
  copiar valores secretos a tickets, commits o logs.
