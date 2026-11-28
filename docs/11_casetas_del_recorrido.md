# Casetas del recorrido por La Cordialidad

Para el automóvil de categoría I ordinaria y la fecha revisada, 27 de noviembre de 2026, los pasos documentados suman **25.900 COP por sentido**. La ida cruza Bayunca y después Galapa. El regreso invierte el orden. El cruce posterior con los inventarios oficiales confirma ese importe como total documentado para cada uno de estos dos trazados y esa categoría y fecha.

| Estación oficial | Evidencia de identidad | Tarifa ordinaria |
|---|---|---:|
| Bayunca | Ruta 9006, PR oficial 19+630. Las casetas OSM quedan entre los postes 19 y 20 y a 4,8 y 9,9 m del punto de INVÍAS. ANI identifica la estación 102 en Clemencia. | 12.600 COP |
| Galapa | Ruta 9006, PR oficial 101+651. Las casetas OSM rotuladas «Baranoa» quedan entre los postes 101 y 102, a 86,4 y 92,3 m del punto de INVÍAS. La estación ANI 122 se llama Galapa y su municipio es Baranoa. | 13.300 COP |

El inventario de INVÍAS indica cobro en ambos sentidos. En cada sentido, C++ atravesó un nodo de caseta distinto sobre una vía OSM con peaje y sentido único. Para esta revisión elegimos la arista de llegada como lugar de registro del paso. El PR acota la ubicación y las distancias a postes se miden en línea geodésica. Los distintos desplazamientos que publican las fuentes dentro del kilómetro quedan conservados. La discrepancia de coordenadas con UTPN sigue abierta.

Las cuatro decisiones se guardan en SQLite en `reviewed_crossing`. Cada fila enlaza arista dirigida, nodo, estación, revisión y referencia de precio. El [informe por recorrido](../data/validation/pilot_caribe_2026-11-27/directed/reviewed_crossings.json) conserva también los IDs OSM, las distancias a postes y la procedencia. Los importes del informe están en centavos de COP.

La [captura de postes de INVÍAS](../data/raw/postes_9006_piloto/postes_manifest.json) identifica la consulta y el hash del archivo. Los artículos 2 y 6 de la [resolución tarifaria archivada](../data/raw/pilot_extra_20261127T233900168441Z/caribe_final_20263040027835.pdf) respaldan los importes. La identidad elegida se limita a estos cuatro nodos del piloto.

Para repetir la revisión sobre la base del proyecto, ejecutar desde su raíz:

```powershell
.venv-validation/Scripts/python.exe -m scripts.review_pilot_crossings --apply
```


## Cobertura oficial de ambos trazados

Se compararon las geometrías completas de las 183 aristas de ida y las 212 de regreso con las 125 observaciones geográficas de ANI y las 179 de INVÍAS. Se midió la distancia de cada punto a cada línea en EPSG:9377 y se revisaron las estaciones dentro de 2 km, incluidos los desvíos por vías secundarias. Los dos pasos cobrables de cada sentido coinciden con las casetas y aristas revisadas.

La capa ANI también sitúa Arroyo de Piedra a 14 m de ambas líneas. Lo registra como suspendido. Su tabla tarifaria conserva un valor de 17.400 COP para categoría I. ANI documentó la falta de instalación y operación y enumeró las seis estaciones entregadas a INVÍAS en julio de 2026. Arroyo de Piedra queda excluido del cobro. La siguiente estación más cercana, Juan Mina, está a más de 2,35 km. El total documentado es de 25.900 COP por sentido y 51.800 COP para ida y regreso con los mismos accesos y condiciones.

[Revisión completa por estación y sentido](../data/validation/pilot_caribe_2026-11-27/directed/official_toll_coverage.json) · [Estaciones entregadas a INVÍAS](https://wwwold.ani.gov.co/desde-este-22-de-julio-el-proyecto-ip-autopistas-del-caribe-corredor-de-carga-cartagena-barranquilla).

La auditoría se reproduce desde la raíz con `.venv-validation/Scripts/python.exe -m scripts.audit_official_toll_coverage`. El resultado se refiere a estos recorridos y capturas. La publicación de la red completa sigue su revisión propia.
