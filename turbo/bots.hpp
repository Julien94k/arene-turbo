// Pilotes automatiques de l'Arène Turbo. Réseaux, observations, actions et niveaux repris de ByteBotpack
// (SubparNova, MIT, voir licences/LICENCE-ByteBotpack.txt), calculés ici sans PyTorch.
// Les positions sont dans le repère de RocketGPU, celui de l'entraînement du réseau.
#pragma once
#include <rocketgpu/rlbotv5.h>
#include <rocketgpu/rocketgpu.h>
#include <algorithm>
#include <array>
#include <cmath>
#include <condition_variable>
#include <cstdint>
#include <cstring>
#include <mutex>
#include <random>
#include <stdexcept>
#include <thread>
#include <vector>
#if defined(__x86_64__)
#include <cpuid.h>
#endif

namespace bots {
namespace rg = rocketgpu;
constexpr int ENTREES = 233, ACTIONS = 90, DALLES = 34, VOITURES = 6;
constexpr int RETARD = 7; // pas entre une décision et son application, comme à l'entraînement

// ---------------------------------------------------------------------------------------------- Réseau

class Reseau {
    struct Couche {
        int entrees = 0, sorties = 0;
        std::vector<float> poids; // rangés par entrée : une entrée nulle (ReLU) se saute entièrement
        std::vector<float> biais, echelle, decalage;
    };
    std::vector<Couche> couches;

    static float demi(uint16_t h) {
        const uint32_t signe = uint32_t(h & 0x8000) << 16;
        int exposant = (h >> 10) & 31;
        uint32_t mantisse = h & 1023;
        if (exposant == 0) {
            const float v = std::ldexp(float(mantisse), -24);
            return signe ? -v : v;
        }
        const uint32_t bits = signe | uint32_t(exposant + 112) << 23 | mantisse << 13;
        float v;
        std::memcpy(&v, &bits, 4);
        return v;
    }

    __attribute__((always_inline)) static inline void corps(const Couche &c, const float *x, float *y) {
        const int n = c.sorties;
        std::memcpy(y, c.biais.data(), n * sizeof(float));
        int actifs[4], k = 0;
        for (int j = 0; j < c.entrees; ++j) {
            if (x[j] != 0.f) actifs[k++] = j;
            if (k < 4 && !(j == c.entrees - 1 && k > 0)) continue;
            const float *p[4];
            float v[4];
            for (int i = 0; i < 4; ++i) {
                p[i] = c.poids.data() + size_t(i < k ? actifs[i] : actifs[0]) * n;
                v[i] = i < k ? x[actifs[i]] : 0.f;
            }
            const float *__restrict a = p[0], *__restrict b = p[1], *__restrict d = p[2], *__restrict e = p[3];
            float *__restrict s = y;
            for (int i = 0; i < n; ++i) s[i] += a[i] * v[0] + b[i] * v[1] + d[i] * v[2] + e[i] * v[3];
            k = 0;
        }
    }
#if defined(__x86_64__)
    __attribute__((target("avx2,fma"))) static void rapide(const Couche &c, const float *x, float *y) { corps(c, x, y); }
    static bool avx2() {
        unsigned a, b, c, d, bas, haut;
        if (!__get_cpuid(1, &a, &b, &c, &d) || !(c & bit_FMA) || !(c & bit_OSXSAVE)) return false;
        __asm__("xgetbv" : "=a"(bas), "=d"(haut) : "c"(0)); // le système sauvegarde-t-il les grands registres ?
        return (bas & 6) == 6 && __get_cpuid_count(7, 0, &a, &b, &c, &d) && (b & bit_AVX2);
    }
#else
    static void rapide(const Couche &c, const float *x, float *y) { corps(c, x, y); }
    static bool avx2() { return false; }
#endif
    static void simple(const Couche &c, const float *x, float *y) { corps(c, x, y); }

public:
    bool pret() const { return !couches.empty(); }

    // Format écrit par convertir_bots.py.
    void charger(const uint8_t *d, size_t taille) {
        size_t place = 8;
        auto octets = [&](size_t n) {
            if (n > taille - place) throw std::runtime_error("Réseau tronqué");
            const uint8_t *p = d + place;
            place += n;
            return p;
        };
        if (taille < 12 || std::memcmp(d, "TURBOBT1", 8) != 0) throw std::runtime_error("Ce fichier n'est pas un réseau de bot");
        uint32_t n, t[17];
        std::memcpy(&n, octets(4), 4);
        if (n < 1 || n > 16) throw std::runtime_error("Nombre de couches invalide");
        std::memcpy(t, octets(4 * (n + 1)), 4 * (n + 1));
        if (t[0] != ENTREES || t[n] != ACTIONS) throw std::runtime_error("Tailles du réseau inattendues");
        for (uint32_t i = 0; i <= n; ++i)
            if (t[i] < 1 || t[i] > 4096) throw std::runtime_error("Couche trop grande");
        std::vector<Couche> lues(n);
        for (uint32_t i = 0; i < n; ++i) {
            auto &c = lues[i];
            c.entrees = int(t[i]);
            c.sorties = int(t[i + 1]);
            const size_t total = size_t(t[i]) * t[i + 1];
            const uint8_t *p = octets(total * 2);
            c.poids.resize(total);
            for (int s = 0; s < c.sorties; ++s)
                for (int e = 0; e < c.entrees; ++e) {
                    uint16_t h;
                    std::memcpy(&h, p + 2 * (size_t(s) * c.entrees + e), 2);
                    c.poids[size_t(e) * c.sorties + s] = demi(h);
                }
            auto vecteur = [&](std::vector<float> &v) {
                v.resize(c.sorties);
                std::memcpy(v.data(), octets(4 * size_t(c.sorties)), 4 * size_t(c.sorties));
            };
            vecteur(c.biais);
            if (i + 1 < n) {
                vecteur(c.echelle);
                vecteur(c.decalage);
            }
        }
        if (place != taille) throw std::runtime_error("Réseau trop long");
        couches = std::move(lues);
    }

    void calculer(const float *entree, float *sortie) const {
        static const bool avx = avx2();
        float a[4096], b[4096];
        const float *x = entree;
        for (size_t i = 0; i < couches.size(); ++i) {
            const auto &c = couches[i];
            float *y = i % 2 ? a : b;
            (avx ? rapide : simple)(c, x, y);
            if (!c.echelle.empty()) {
                double somme = 0, carres = 0;
                for (int k = 0; k < c.sorties; ++k) somme += y[k];
                const double moyenne = somme / c.sorties;
                for (int k = 0; k < c.sorties; ++k) carres += (y[k] - moyenne) * (y[k] - moyenne);
                const float m = float(moyenne), r = float(1.0 / std::sqrt(carres / c.sorties + 1e-5));
                for (int k = 0; k < c.sorties; ++k) y[k] = std::max(0.f, (y[k] - m) * r * c.echelle[k] + c.decalage[k]);
            }
            x = y;
        }
        std::memcpy(sortie, x, ACTIONS * sizeof(float));
    }
};

// --------------------------------------------------------------------------------------------- Actions

struct Action {
    float v[8] = {}; // gaz, volant, tangage, lacet, roulis, saut, turbo, dérapage
    rg::CarControls commandes() const {
        rg::CarControls c;
        c.throttle = v[0]; c.steer = v[1]; c.pitch = v[2]; c.yaw = v[3]; c.roll = v[4];
        c.jump = v[5] > .5f; c.boost = v[6] > .5f; c.handbrake = v[7] > .5f;
        return c;
    }
};

struct Table {
    std::vector<Action> actions;
    std::vector<uint8_t> sol, air, saut, turbo;

    Table() {
        const float b[] = {0, 1}, f[] = {-1, 0, 1};
        for (float gaz : f) for (float volant : f) for (float boost : b) for (float frein : b)
            if (boost == 0 || gaz == 1) actions.push_back({{gaz, volant, 0, volant, 0, 0, boost, frein}});
        const size_t n = actions.size();
        for (float tangage : f) for (float lacet : f) for (float roulis : f) for (float s : b) for (float boost : b) {
            if (s == 1 && lacet != 0) continue;
            if (tangage == 0 && roulis == 0 && s == 0) continue;
            const float frein = s == 1 && (tangage != 0 || lacet != 0 || roulis != 0);
            actions.push_back({{boost, lacet, tangage, lacet, roulis, s, boost, frein}});
        }
        for (size_t i = 0; i < actions.size(); ++i) {
            const auto &v = actions[i].v;
            sol.push_back(i < n);
            saut.push_back(v[5] != 0);
            turbo.push_back(v[6] != 0);
            // L'entraînement oublie la première action aérienne (inégalité stricte) : la garder exclue.
            air.push_back(i < n ? v[0] == v[6] && (v[3] != 0) == (v[7] != 0) : i > n && v[5] == 0);
        }
    }

    void permises(const rg::CarState &c, uint8_t *m) const {
        const bool retournee = c.world_contact.has_contact && c.world_contact.contact_normal.z > .9f;
        const bool peut_sauter = c.HasFlipOrJump() || retournee;
        for (int i = 0; i < ACTIONS; ++i) {
            m[i] = c.is_on_ground ? sol[i] : air[i];
            if (c.boost <= 0.f && turbo[i]) m[i] = 0;
            if (peut_sauter && saut[i]) m[i] = 1;
        }
    }
};

// ---------------------------------------------------------------------------------------- Observations

struct Terrain {
    std::array<int, DALLES> ordre{}; // ordre de l'entraînement -> indice de RocketGPU

    explicit Terrain(const rg::SimConfig &cfg, size_t nombre) {
        static const float xy[DALLES][2] = {
            {0, -4240}, {-1792, -4184}, {1792, -4184}, {-3072, -4096}, {3072, -4096}, {-940, -3308}, {940, -3308},
            {0, -2816}, {-3584, -2484}, {3584, -2484}, {-1788, -2300}, {1788, -2300}, {-2048, -1036}, {0, -1024},
            {2048, -1036}, {-3584, 0}, {-1024, 0}, {1024, 0}, {3584, 0}, {-2048, 1036}, {0, 1024}, {2048, 1036},
            {-1788, 2300}, {1788, 2300}, {-3584, 2484}, {3584, 2484}, {0, 2816}, {-940, 3310}, {940, 3308},
            {-3072, 4096}, {3072, 4096}, {-1792, 4184}, {1792, 4184}, {0, 4240}};
        for (int i = 0; i < DALLES; ++i) {
            ordre[i] = -1;
            for (size_t j = 0; j < nombre; ++j) {
                const auto &p = cfg.boost_pads[j].pos;
                if (std::hypot(p.x - xy[i][0], p.y - xy[i][1]) < 8.f) ordre[i] = int(j);
            }
            if (ordre[i] < 0) throw std::runtime_error("Dalles différentes du terrain d'entraînement des bots");
        }
    }
};

struct Plume {
    float *p;
    float s; // -1 pour l'équipe orange, qui voit le terrain tourné d'un demi-tour
    void nombre(float v) { *p++ = v; }
    void vecteur(const rg::Vec3 &v, float k) { nombre(v.x * s * k); nombre(v.y * s * k); nombre(v.z * k); }
};

inline float produit(const rg::Vec3 &a, const rg::Vec3 &b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
inline rg::Vec3 moins(const rg::Vec3 &a, const rg::Vec3 &b) { return {a.x - b.x, a.y - b.y, a.z - b.z}; }
inline rg::Vec3 plafonner(const rg::Vec3 &v, float maximum) {
    const float n = std::sqrt(produit(v, v)), k = n > maximum ? maximum / n : 1.f;
    return {v.x * k, v.y * k, v.z * k};
}

constexpr float K_POS = 1 / 5000.f, K_VIT = 1 / 2300.f, K_ROT = 1 / 3.f;

inline void decrire(Plume &o, const rg::CarState &c, const rg::BallState &balle) {
    const auto vel = plafonner(c.vel, 2300.f), rot = plafonner(c.ang_vel, 5.5f);
    auto local = [&](const rg::Vec3 &v, float k) {
        // Les axes et le vecteur tournent ensemble : le produit est le même pour les deux équipes.
        o.nombre(produit(v, c.basis_forward) * k);
        o.nombre(produit(v, c.basis_right) * k);
        o.nombre(produit(v, c.basis_up) * k);
    };
    o.vecteur(c.pos, K_POS);
    o.vecteur(c.basis_forward, 1);
    o.vecteur(c.basis_up, 1);
    o.vecteur(vel, K_VIT);
    o.vecteur(rot, K_ROT);
    local(rot, K_ROT);
    local(moins(balle.pos, c.pos), K_POS);
    local(moins(balle.vel, vel), K_VIT);
    o.nombre(c.boost / 100);
    o.nombre(c.is_on_ground);
    o.nombre(c.HasFlipOrJump());
    o.nombre(c.is_demoed);
    o.nombre(rg::RlbotV5HasJumped(c));
    o.nombre(1);
}

// ---------------------------------------------------------------------------------------------- Niveaux

// 1 à 21 : trois paliers par rang, de bronze à grand champion. 22 : Kilobyte entier. 23 : Megabyte.
struct Reglage {
    int reseau = 0; // 0 Kilobyte, 1 Megabyte
    int intervalle = 8, candidats = 1;
    float temperature = 1, minimum = 0, part = 1;
};

inline Reglage reglage(float niveau, int format) {
    struct Palier { float temperature, candidats, minimum, part, intervalle; };
    static const Palier paliers[3][22] = {
        {{2.5f, 13, .0125f, .115f, 40}, {2.5f, 13, .0132082f, .1192492f, 38}, {2.5f, 13, .0136803f, .122082f, 36},
         {2.5f, 12, .0141596f, .1249574f, 35}, {2.5f, 12, .0151691f, .1301706f, 32}, {2.5f, 12, .0162615f, .1349869f, 30},
         {2.5f, 12, .0164062f, .135625f, 30}, {2.5f, 12, .0174547f, .1398188f, 29}, {2.5f, 12, .0180818f, .1423273f, 28},
         {2.475939f, 12, .0212365f, .1612493f, 26}, {2.455702f, 12, .0222766f, .1707109f, 26}, {2.415227f, 12, .0243566f, .1896341f, 25},
         {2.258993f, 11, .0323857f, .2626787f, 24}, {2.14216f, 11, .0383899f, .3173016f, 23}, {2.054126f, 11, .0431431f, .3564084f, 22},
         {1.904803f, 10, .0515906f, .4192914f, 20}, {1.835492f, 10, .056389f, .4406178f, 18}, {1.74f, 9, .063f, .47f, 16},
         {1.307447f, 6, .1133244f, .6720596f, 14}, {1.11836f, 3, .0615472f, .8532336f, 11}, {1.011836f, 2, .0061547f, .97f, 9},
         {1, 1, 0, 1, 8}},
        {{2.5f, 12, .010136f, .1105438f, 38}, {2.5f, 12, .0130682f, .1222726f, 34}, {2.5f, 12, .0140983f, .126393f, 33},
         {2.5f, 12, .0155728f, .1322911f, 31}, {2.5f, 12, .0160414f, .1341658f, 30}, {2.5f, 12, .0172216f, .1388863f, 29},
         {2.5f, 12, .0180969f, .1423876f, 28}, {2.475571f, 12, .0209896f, .1603578f, 26}, {2.469006f, 12, .0215928f, .1644907f, 26},
         {2.372238f, 12, .0265659f, .2097331f, 25}, {2.24007f, 11, .0333582f, .2715257f, 24}, {2.224268f, 11, .0341703f, .2789135f, 24},
         {2.176962f, 11, .0366014f, .301031f, 23}, {2.054395f, 10, .0429003f, .3583345f, 22}, {1.901763f, 10, .051801f, .4202268f, 20},
         {1.887365f, 10, .0527978f, .424657f, 19}, {1.768312f, 9, .0610399f, .4612885f, 17}, {1.491848f, 7, .0944105f, .5814722f, 16},
         {1.290831f, 6, .123467f, .6720341f, 15}, {1.152061f, 4, .0790715f, .8114449f, 12}, {1.07709f, 3, .040087f, .904408f, 10},
         {1, 1, 0, 1, 8}},
        {{2.5f, 12, .0134085f, .120451f, 37}, {2.5f, 12, .0138004f, .1228023f, 36}, {2.5f, 12, .0145552f, .1273312f, 33},
         {2.5f, 12, .01625f, .135f, 31}, {2.5f, 12, .0175191f, .1400764f, 29}, {2.5f, 12, .0192957f, .147183f, 27},
         {2.495107f, 12, .0200658f, .151545f, 26}, {2.458465f, 12, .0221346f, .1694192f, 26}, {2.437719f, 12, .0232007f, .1791182f, 25},
         {2.367945f, 12, .0267865f, .21174f, 25}, {2.25316f, 11, .0326855f, .2654059f, 24}, {2.161077f, 11, .0374178f, .3084575f, 23},
         {2.108751f, 10, .0401069f, .3329217f, 22}, {1.961f, 10, .0477f, .402f, 21}, {1.921176f, 10, .0504571f, .4142536f, 20},
         {1.829301f, 10, .0568176f, .4425229f, 18}, {1.784082f, 9, .0599482f, .4564364f, 17}, {1.45f, 7, .096f, .6f, 16},
         {1.3f, 6, .122f, .668f, 15}, {1.215753f, 5, .1121913f, .7324668f, 13}, {1.107528f, 3, .0559144f, .8666656f, 11},
         {1, 1, 0, 1, 8}}};
    Reglage r;
    if (niveau >= 22.f) {
        r.reseau = niveau >= 23.f;
        return r;
    }
    const auto &t = paliers[std::clamp(format, 1, 3) - 1];
    niveau = std::clamp(niveau, 1.f, 22.f);
    const int i = std::min(int(niveau) - 1, 20);
    const float u = niveau - 1 - i;
    auto mele = [u](float a, float b) { return a + u * (b - a); };
    r.intervalle = int(std::lround(mele(t[i].intervalle, t[i + 1].intervalle)));
    r.temperature = mele(t[i].temperature, t[i + 1].temperature);
    r.candidats = int(std::lround(mele(t[i].candidats, t[i + 1].candidats)));
    r.minimum = mele(t[i].minimum, t[i + 1].minimum);
    r.part = mele(t[i].part, t[i + 1].part);
    return r;
}

// À l'engagement, les rangs moyens jouent plus juste pour ne pas rater le ballon immobile.
inline void proteger(Reglage &r, float niveau) {
    const bool argent_passe = niveau >= 7.f && niveau < 10.f;
    r.intervalle = argent_passe ? 10 : 8;
    r.temperature = std::min(r.temperature, argent_passe ? 1.3f : 1.2f);
    r.candidats = std::min(r.candidats, 4);
    r.minimum = std::max(r.minimum, .12f);
    r.part = std::max(r.part, argent_passe ? .6f : .7f);
}

// Tirage d'une action : la meilleure garde une part fixe, les autres se partagent le reste.
inline int choisir(const float *notes, const uint8_t *permises, const Reglage &r, std::mt19937 &hasard) {
    int meilleure = -1;
    for (int i = 0; i < ACTIONS; ++i)
        if (permises[i] && (meilleure < 0 || notes[i] > notes[meilleure])) meilleure = i;
    if (r.candidats <= 1 || r.part >= 1.f) return meilleure;
    std::vector<int> autres;
    const float seuil = r.minimum > 0 ? std::log(r.minimum) : -1e30f;
    for (int i = 0; i < ACTIONS; ++i)
        if (permises[i] && i != meilleure && notes[i] - notes[meilleure] >= seuil) autres.push_back(i);
    std::sort(autres.begin(), autres.end(), [&](int a, int b) { return notes[a] > notes[b]; });
    if (int(autres.size()) > r.candidats - 1) autres.resize(r.candidats - 1);
    std::uniform_real_distribution<double> uniforme(0, 1);
    if (autres.empty() || uniforme(hasard) < r.part) return meilleure;
    std::vector<double> poids;
    double total = 0;
    for (int i : autres) total += poids.emplace_back(std::exp((notes[i] - notes[autres[0]]) / r.temperature));
    double tirage = uniforme(hasard) * total;
    for (size_t i = 0; i < autres.size(); ++i)
        if ((tirage -= poids[i]) <= 0) return autres[i];
    return autres.back();
}

// --------------------------------------------------------------------------------------------- Équipage

struct Scene {
    const rg::CarState *voitures;
    const rg::Team *equipes;
    int nombre;
    const rg::BallState *balle;
    const std::vector<rg::BoostPadState> *dalles;
};

class Equipage {
    struct Bot {
        float niveau = 0; // 0 : la voiture n'est pas pilotée ici
        Action action, commandes;
        int64_t decision = 0, application = -1;
        bool en_calcul = false, script = false;
    };
    struct Travail {
        int place;
        Reglage reglage;
        std::array<float, ENTREES> entree;
        std::array<uint8_t, ACTIONS> permises;
        int resultat = 0;
    };
    Table table;
    std::array<Reseau, 2> reseaux;
    std::array<Bot, VOITURES> bots;
    std::array<std::mt19937, VOITURES> hasards;
    int64_t pas = 0;
    bool engagement = false;
    int tireurs[2] = {-1, -1};

    // Le réseau tourne hors du fil du jeu : l'action n'est attendue que RETARD pas plus tard.
    std::vector<Travail> travaux;
    std::thread fil;
    std::mutex verrou;
    std::condition_variable reveil, termine;
    bool occupe = false, arret = false;

    void traiter() {
        for (auto &t : travaux) {
            float notes[ACTIONS];
            reseaux[t.reglage.reseau].calculer(t.entree.data(), notes);
            t.resultat = choisir(notes, t.permises.data(), t.reglage, hasards[t.place]);
        }
    }

    void boucle() {
        std::unique_lock<std::mutex> l(verrou);
        while (true) {
            reveil.wait(l, [&] { return occupe || arret; });
            if (arret) return;
            l.unlock();
            traiter();
            l.lock();
            occupe = false;
            termine.notify_all();
        }
    }

    void recueillir() {
        {
            std::unique_lock<std::mutex> l(verrou);
            termine.wait(l, [&] { return !occupe; });
        }
        for (auto &t : travaux) {
            auto &b = bots[t.place];
            if (b.en_calcul) b.action = table.actions[t.resultat];
            b.en_calcul = false;
        }
        travaux.clear();
    }

    Travail preparer(int place, const Scene &s, const Terrain &terrain, const Reglage &r) const {
        Travail t{place, r, {}, {}, 0};
        const bool orange = s.equipes[place] == rg::Team::Orange;
        Plume o{t.entree.data(), orange ? -1.f : 1.f};
        o.vecteur(s.balle->pos, K_POS);
        o.vecteur(s.balle->vel, K_VIT);
        o.vecteur(s.balle->ang_vel, K_ROT);
        for (float v : bots[place].commandes.v) o.nombre(v);
        for (int i = 0; i < DALLES; ++i) {
            const auto &d = *s.dalles;
            const auto &active = d[terrain.ordre[orange ? DALLES - 1 - i : i]];
            // Ce réseau a appris avec les chronos lus du côté opposé : reproduire cette particularité.
            const auto &chrono = d[terrain.ordre[orange ? i : DALLES - 1 - i]];
            o.nombre(active.is_active ? 1.f : 1.f / (1.f + std::max(0.f, chrono.is_active ? 0.f : chrono.cooldown)));
        }
        std::vector<int> allies, adversaires;
        for (int i = 0; i < s.nombre; ++i)
            if (i != place) (s.equipes[i] == s.equipes[place] ? allies : adversaires).push_back(i);
        allies.resize(std::min<size_t>(allies.size(), 2));
        adversaires.resize(std::min<size_t>(adversaires.size(), 3));
        o.nombre(allies.size() / 2.f);
        o.nombre(adversaires.size() / 3.f);
        decrire(o, s.voitures[place], *s.balle);
        for (int i : allies) decrire(o, s.voitures[i], *s.balle);
        o.p += 30 * (2 - allies.size());
        for (int i : adversaires) decrire(o, s.voitures[i], *s.balle);
        table.permises(s.voitures[place], t.permises.data());
        return t;
    }

    static float ecart(const rg::CarState &c, const rg::BallState &b) { return std::hypot(c.pos.x - b.pos.x, c.pos.y - b.pos.y); }

    // Bronze et argent foncent tout droit à l'engagement, comme des débutants.
    Action foncer(const rg::CarState &c, const rg::BallState &b) const {
        const rg::Vec3 cible(b.pos.x - c.pos.x, b.pos.y - c.pos.y, 0);
        const float angle = std::atan2(produit(cible, c.basis_right), produit(cible, c.basis_forward));
        Action a;
        a.v[0] = 1;
        a.v[1] = std::clamp(angle * 3.f, -1.f, 1.f);
        a.v[6] = c.is_on_ground && c.boost > 0 && std::hypot(c.vel.x, c.vel.y) < 2200.f && std::abs(angle) < .35f;
        return a;
    }

public:
    ~Equipage() {
        {
            std::lock_guard<std::mutex> l(verrou);
            arret = true;
        }
        reveil.notify_all();
        if (fil.joinable()) fil.join();
    }

    void charger(int lequel, const uint8_t *donnees, size_t taille) {
        recueillir();
        reseaux.at(lequel).charger(donnees, taille);
    }
    void regler(int place, float niveau) { bots.at(place).niveau = niveau; }
    float niveau(int place) const { return bots.at(place).niveau; }
    void semer(uint32_t graine) {
        recueillir();
        for (int i = 0; i < VOITURES; ++i) hasards[i].seed(graine * 7919u + uint32_t(i));
    }
    const Reseau &reseau(int i) const { return reseaux.at(i); }

    std::vector<float> observer(int place, const Scene &s, const Terrain &terrain) const {
        const auto t = preparer(place, s, terrain, {});
        return {t.entree.begin(), t.entree.end()};
    }

    void recommencer(const Scene &s) {
        recueillir();
        pas = 0;
        engagement = true;
        tireurs[0] = tireurs[1] = -1;
        for (int i = 0; i < s.nombre; ++i) {
            const float niv = bots[i].niveau;
            bots[i] = {};
            bots[i].niveau = niv;
            int &t = tireurs[int(s.equipes[i])];
            const float cote = s.equipes[i] == rg::Team::Orange ? -1.f : 1.f;
            const float d = t < 0 ? 0.f : ecart(s.voitures[i], *s.balle) - ecart(s.voitures[t], *s.balle);
            if (t < 0 || d < -1.f || (std::abs(d) <= 1.f && cote * s.voitures[i].pos.x > cote * s.voitures[t].pos.x)) t = i;
        }
    }

    // Met à jour les commandes des voitures pilotées, avant chaque pas de physique.
    void piloter(const Scene &s, const Terrain &terrain, rg::CarControls *commandes) {
        bool pilotees = false;
        for (int i = 0; i < s.nombre; ++i) pilotees |= bots[i].niveau > 0 && reseaux[bots[i].niveau >= 23.f].pret();
        if (!pilotees) return;
        const auto &b = *s.balle;
        if (engagement) {
            engagement = std::abs(b.pos.x) < 1 && std::abs(b.pos.y) < 1 && b.pos.z < 120 && std::sqrt(produit(b.vel, b.vel)) < 10;
            for (int i = 0; i < s.nombre; ++i) engagement &= s.voitures[i].latest_touch_tick == ~0ULL;
        }
        int camps[2] = {};
        for (int i = 0; i < s.nombre; ++i) ++camps[int(s.equipes[i])];
        bool attendre = false;
        for (int i = 0; i < s.nombre; ++i) attendre |= bots[i].en_calcul && pas >= bots[i].application;
        if (attendre) recueillir();
        std::vector<Travail> nouveaux;
        for (int i = 0; i < s.nombre; ++i) {
            auto &bot = bots[i];
            if (bot.niveau <= 0 || !reseaux[bot.niveau >= 23.f].pret()) continue;
            const bool script = engagement && bot.niveau < 7.f && tireurs[int(s.equipes[i])] == i && ecart(s.voitures[i], b) > 400.f;
            if (bot.script && !script) {
                bot.decision = pas;
                bot.application = -1;
            }
            bot.script = script;
            if (script) {
                bot.commandes = foncer(s.voitures[i], b);
            } else if (bot.application >= 0 && pas >= bot.application) {
                bot.commandes = bot.action;
                bot.application = -1;
            }
            if (!script && pas >= bot.decision) {
                auto r = reglage(bot.niveau, std::max(camps[0], camps[1]));
                if (engagement && bot.niveau >= 7.f && bot.niveau < 22.f) proteger(r, bot.niveau);
                nouveaux.push_back(preparer(i, s, terrain, r));
                bot.decision = pas + r.intervalle;
                bot.application = pas + RETARD;
                bot.en_calcul = true;
            }
            commandes[i] = bot.commandes.commandes();
        }
        if (!nouveaux.empty()) {
            // Une décision d'un autre bot peut être encore en cours : la recueillir avant d'en lancer d'autres.
            recueillir();
            for (auto &t : nouveaux) bots[t.place].en_calcul = true;
            travaux = std::move(nouveaux);
            if (pas == 0) {
                // Au coup d'envoi, le décompte a laissé aux bots le temps de choisir : appliquer tout de suite.
                traiter();
                for (auto &t : travaux) {
                    auto &bot = bots[t.place];
                    bot.action = bot.commandes = table.actions[t.resultat];
                    bot.en_calcul = false;
                    bot.application = -1;
                    commandes[t.place] = bot.commandes.commandes();
                }
                travaux.clear();
            } else {
                if (!fil.joinable()) fil = std::thread([this] { boucle(); });
                {
                    std::lock_guard<std::mutex> l(verrou);
                    occupe = true;
                }
                reveil.notify_one();
            }
        }
        ++pas;
    }
};
}
