FROM debian:trixie-slim

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates python3-venv swi-prolog-nox \
    && rm -rf /var/lib/apt/lists/* \
    && python3 -m venv /opt/pyperplan \
    && /opt/pyperplan/bin/pip install --no-cache-dir pyperplan==2.1 \
    && useradd --system --user-group --no-create-home penguin \
    && install -d -o penguin -g penguin /app

ENV LANG=C.UTF-8 LC_ALL=C.UTF-8 PATH="/opt/pyperplan/bin:${PATH}" PORT=10000
WORKDIR /app

COPY gugu_penguin.pl gugu_web_ui.pl adversary_domain.pddl ./
COPY --chown=penguin:penguin adversary_problem.pddl ./
COPY three.min.js fflate.min.js FBXLoader.js GLTFLoader.js diorama_3d.js gugu.fbx ./
COPY guide/ guide/
COPY story/ story/

USER penguin
EXPOSE 10000

CMD ["swipl", "-q", "-s", "gugu_penguin.pl", "-g", "getenv('PORT', PortText), atom_number(PortText, Port), start_web(Port), thread_get_message(_)", "-t", "halt"]
