// Extension de physique locale. Le stade est fourni par Godot, en mètres.
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/variant/utility_functions.hpp>
#include <rocketgpu/rocketgpu.h>
#include "bots.hpp"
#include <cmath>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <memory>
#include <vector>

using namespace godot;
namespace rg = rocketgpu;

namespace {
// Le chargeur natif réserve la mémoire d'après l'en-tête. Contrôler d'abord
// la série entière avant de lui passer un dossier fourni par le joueur.
void verifier_soccar(const char *racine) {
    for (int i = 0; i < 16; ++i) {
        auto chemin = std::filesystem::path(racine) / "soccar" / ("mesh_" + std::to_string(i) + ".cmf");
        std::ifstream fichier(chemin, std::ios::binary);
        int32_t tailles[2] = {};
        fichier.read(reinterpret_cast<char *>(tailles), sizeof(tailles));
        if (!fichier || tailles[0] <= 0 || tailles[0] > 32768 || tailles[1] <= 0 || tailles[1] > 98304 ||
                std::filesystem::file_size(chemin) != 8u + 12u * (tailles[0] + tailles[1]))
            throw std::runtime_error("CMF absent ou invalide : " + chemin.filename().string());
    }
}

rg::Vec3 vers_sim(Vector3 v) { return {-v.x * 100, -v.z * 100, v.y * 100}; }
Vector3 vers_jeu(rg::Vec3 v) { return {-v.x * .01f, v.z * .01f, -v.y * .01f}; }

// Changement de repère de déterminant -1. Les vecteurs axiaux changent de signe.
void ecrire(float *p, const rg::Vec3 &v) {
    Vector3 a = vers_jeu(v);
    p[0] = a.x; p[1] = a.y; p[2] = a.z;
}

template <class Corps> void etat(float *p, const Corps &corps) {
    ecrire(p, corps.pos);
    ecrire(p + 3, corps.vel);
    const auto &f = corps.basis_forward;
    const auto &h = corps.basis_up;
    p[6] = -f.x; p[7] = f.z; p[8] = -f.y;
    p[9] = -h.x; p[10] = h.z; p[11] = -h.y;
    const auto &v = corps.ang_vel;
    p[12] = v.x; p[13] = -v.z; p[14] = v.y;
}
}

class PiloteTurbo : public RefCounted {
    GDCLASS(PiloteTurbo, RefCounted)
    std::unique_ptr<rg::BatchSim> moteur;
    // La place 0 est celle du joueur. Les suivantes ne servent qu'en match.
    std::array<rg::CarState, bots::VOITURES> voitures;
    std::array<rg::Team, bots::VOITURES> equipes{};
    int nombre = 1;
    rg::BallState balle;
    std::vector<rg::BoostPadState> dalles;
    bool boost_infini = false;
    std::array<uint64_t, bots::VOITURES> touches_lues;
    std::array<rg::CarControls, bots::VOITURES> jouees{};
    std::unique_ptr<bots::Terrain> terrain_bots;
    bots::Equipage equipage;

    bots::Scene scene() const { return {voitures.data(), equipes.data(), nombre, &balle, &dalles}; }

    // 0 en l'air, 1 sur le terrain, 2 quand c'est le ballon que touchent au moins trois roues (flip reset).
    static float appui(const rg::CarState &v) {
        if (!v.is_on_ground) return 0.f;
        const int m = v.world_contact.wheel_ball_mask;
        return (m & 1) + (m >> 1 & 1) + (m >> 2 & 1) + (m >> 3 & 1) >= 3 ? 2.f : 1.f;
    }

    PackedFloat32Array lire() {
        moteur->download_car_states(voitures.data(), nombre);
        moteur->download_ball_states(&balle, 1);
        const auto &voiture = voitures[0];
        PackedFloat32Array a;
        moteur->download_boost_pad_states(dalles.data(), dalles.size());
        a.resize(43 + dalles.size());
        float *p = a.ptrw();
        etat(p, voiture);
        etat(p + 15, balle);
        p[30] = appui(voiture);
        p[31] = voiture.is_boosting;
        p[32] = voiture.boost;
        p[33] = voiture.is_flipping;
        p[34] = voiture.has_flipped;
        p[35] = voiture.is_jumping || voiture.has_double_jumped || voiture.has_flipped;
        p[36] = voiture.latest_touch_tick != ~0ULL && voiture.latest_touch_tick != touches_lues[0];
        touches_lues[0] = voiture.latest_touch_tick;
        ecrire(p + 37, voiture.latest_touch_location);
        const auto &n = voiture.latest_touch_normal;
        p[40] = -n.x; p[41] = n.z; p[42] = -n.y;
        // Le moteur peut différer la réactivation d'un pas après le zéro du chrono.
        for (size_t i = 0; i < dalles.size(); ++i)
            p[43 + i] = dalles[i].is_active ? 0.f : std::fmax(.001f, dalles[i].cooldown);
        return a;
    }

protected:
    static void _bind_methods() {
        ClassDB::bind_method(D_METHOD("configurer", "triangles", "arrondis", "plafond"), &PiloteTurbo::configurer);
        ClassDB::bind_method(D_METHOD("replacer", "depart", "cap", "ballon", "reserve"), &PiloteTurbo::replacer);
        ClassDB::bind_method(D_METHOD("emplacements"), &PiloteTurbo::emplacements);
        ClassDB::bind_method(D_METHOD("lancer", "position", "vitesse", "effet"), &PiloteTurbo::lancer);
        ClassDB::bind_method(D_METHOD("avancer", "gaz", "volant", "tangage", "lacet", "roulis",
            "saut", "turbo", "derapage"), &PiloteTurbo::avancer);
        ClassDB::bind_method(D_METHOD("definir_boost_infini", "actif"), &PiloteTurbo::definir_boost_infini);
        ClassDB::bind_method(D_METHOD("former_equipes", "camps"), &PiloteTurbo::former_equipes);
        ClassDB::bind_method(D_METHOD("engager", "departs", "caps", "ballon", "reserve"), &PiloteTurbo::engager);
        ClassDB::bind_method(D_METHOD("voitures"), &PiloteTurbo::lire_voitures);
        ClassDB::bind_method(D_METHOD("charger_reseau", "lequel", "donnees"), &PiloteTurbo::charger_reseau);
        ClassDB::bind_method(D_METHOD("regler_bot", "place", "niveau"), &PiloteTurbo::regler_bot);
        ClassDB::bind_method(D_METHOD("semer", "graine"), &PiloteTurbo::semer);
        ClassDB::bind_method(D_METHOD("observer", "place"), &PiloteTurbo::observer);
        ClassDB::bind_method(D_METHOD("evaluer", "lequel", "entree"), &PiloteTurbo::evaluer);
    }

public:
    bool configurer(const PackedVector3Array &triangles, const PackedVector3Array &arrondis, double plafond) {
        if (triangles.is_empty() || triangles.size() % 3 != 0 || arrondis.size() % 3 != 0) return false;
        try {
            rg::SimConfig config;
            config.max_cars_per_env = bots::VOITURES;
            config.enable_scoring = 0;
            config.enable_boost_pads = 1;
            config.no_ball_rot = 0;
            config.mutator.recharge_boost_enabled = 0;
            if (std::abs(plafond - 20.48) > .001) return false;
            moteur.reset();
            if (const char *racine = std::getenv("ROCKETGPU_COLLISION_MESH_DIR"); racine && *racine) {
                try {
                    verifier_soccar(racine);
                    moteur = std::make_unique<rg::BatchSim>(config);
                    UtilityFunctions::print("Arène : collisions Soccar chargées (16 CMF).");
                } catch (const std::exception &e) {
                    UtilityFunctions::push_warning("Arène : retour aux collisions intégrées. ", String::utf8(e.what()));
                }
            }
            if (!moteur) {
                rg::ArenaLayout terrain;
                // plans.patch conserve les plans du sol, du plafond et des côtés.
                for (auto lot : {&triangles, &arrondis}) {
                    if (lot->is_empty()) continue;
                    auto &surface = terrain.meshes.emplace_back();
                    for (int i = 0; i < lot->size(); i++) {
                        surface.vertices.push_back(vers_sim((*lot)[i]));
                        surface.indices.push_back(i);
                    }
                }
                moteur = std::make_unique<rg::BatchSim>(config, terrain);
            }
            dalles.resize(moteur->boost_pad_capacity());
            const std::array<rg::CarConfig, bots::VOITURES> chassis{};
            moteur->set_car_configs(chassis.data(), chassis.size());
            terrain_bots = std::make_unique<bots::Terrain>(moteur->config(), dalles.size());
            equipes.fill(rg::Team::Blue);
            nombre = 1;
            repartir();
            return true;
        } catch (const std::exception &e) {
            UtilityFunctions::push_error(String::utf8(e.what()));
            return false;
        }
    }

    PackedVector3Array emplacements() const {
        PackedVector3Array points;
        for (size_t i = 0; i < dalles.size(); ++i) {
            const auto &pad = moteur->config().boost_pads[i];
            Vector3 p = vers_jeu(pad.pos);
            if (!pad.is_big) p.y = 0; // Seules les grandes sphères flottent.
            points.push_back(p);
        }
        return points;
    }

    void repartir() {
        const int32_t n = nombre;
        moteur->set_env_car_count(&n, 1);
        moteur->set_teams(equipes.data(), equipes.size());
    }

    // 0 pour l'équipe bleue, 1 pour l'orange. La première place reste celle du joueur.
    bool former_equipes(const PackedInt32Array &camps) {
        if (!moteur || camps.is_empty() || camps.size() > bots::VOITURES) return false;
        nombre = camps.size();
        for (int i = 0; i < bots::VOITURES; ++i) {
            equipes[i] = i < nombre && camps[i] == 1 ? rg::Team::Orange : rg::Team::Blue;
            equipage.regler(i, 0);
        }
        repartir();
        return true;
    }

    PackedFloat32Array replacer(Vector3 depart, double cap, Vector3 ballon, float reserve) {
        if (nombre != 1) former_equipes({0});
        return engager({depart}, {float(cap)}, ballon, reserve);
    }

    PackedFloat32Array engager(const PackedVector3Array &departs, const PackedFloat32Array &caps, Vector3 ballon, float reserve) {
        if (!moteur || departs.size() != nombre || caps.size() != nombre) return {};
        for (size_t i = 0; i < dalles.size(); ++i) {
            dalles[i] = {};
            dalles[i].is_big = moteur->config().boost_pads[i].is_big;
        }
        moteur->upload_boost_pad_states(dalles.data(), dalles.size());
        touches_lues.fill(~0ULL);
        for (int i = 0; i < nombre; ++i) {
            const double cap = caps[i];
            voitures[i] = {};
            voitures[i].boost = boost_infini ? 100.f : reserve;
            voitures[i].pos = vers_sim(departs[i]);
            voitures[i].rot = {float(std::cos(cap / 2)), 0, 0, float(std::sin(cap / 2))};
        }
        balle = {};
        balle.pos = vers_sim(ballon);
        const rg::EnvState env;
        const std::array<rg::CarControls, bots::VOITURES> neutres{};
        moteur->upload_env_states(&env, 1);
        moteur->upload_car_states(voitures.data(), nombre);
        moteur->upload_ball_states(&balle, 1);
        moteur->upload_controls(neutres.data(), nombre);
        moteur->step(24); // laisser les suspensions prendre appui
        auto a = lire();
        equipage.recommencer(scene());
        return a;
    }

    void lancer(Vector3 position, Vector3 vitesse, Vector3 effet) {
        if (!moteur) return;
        balle = {};
        balle.pos = vers_sim(position);
        balle.vel = vers_sim(vitesse);
        balle.ang_vel = {effet.x, effet.z, -effet.y};
        moteur->upload_ball_states(&balle, 1);
    }

    void definir_boost_infini(bool actif) {
        if (boost_infini == actif || !moteur) return;
        boost_infini = actif;
        auto regles = moteur->config().mutator;
        regles.boost_used_per_second = actif ? 0.f : rg::MutatorConfig{}.boost_used_per_second;
        moteur->set_mutator_config(regles);
        if (boost_infini) {
            moteur->download_car_states(voitures.data(), nombre);
            for (int i = 0; i < nombre; ++i) voitures[i].boost = 100.0f;
            moteur->upload_car_states(voitures.data(), nombre);
        }
    }

    PackedFloat32Array avancer(float gaz, float volant, float tangage, float lacet, float roulis,
                                bool saut, bool turbo, bool derapage) {
        if (!moteur) return {};
        std::array<rg::CarControls, bots::VOITURES> commandes{};
        auto &c = commandes[0];
        c.throttle = gaz; c.steer = volant; c.pitch = tangage;
        c.yaw = lacet; c.roll = roulis;
        c.jump = saut; c.boost = turbo; c.handbrake = derapage;
        // Un bot réglé sur la place 0 prend le volant à la place du joueur (démonstrations et tests).
        equipage.piloter(scene(), *terrain_bots, commandes.data());
        for (int i = 0; i < bots::VOITURES; ++i) jouees[i] = commandes[i];
        moteur->upload_controls(commandes.data(), nombre);
        moteur->step();
        return lire();
    }

    // 32 nombres par voiture, joueur compris, dans l'ordre des places.
    PackedFloat32Array lire_voitures() {
        PackedFloat32Array a;
        a.resize(32 * nombre);
        a.fill(0);
        for (int i = 0; i < nombre; ++i) {
            const auto &v = voitures[i];
            float *p = a.ptrw() + 32 * i;
            etat(p, v);
            p[15] = appui(v);
            p[16] = v.is_boosting;
            p[17] = v.boost;
            p[18] = v.is_flipping;
            p[19] = v.is_jumping || v.has_double_jumped || v.has_flipped;
            p[20] = v.is_jumping;
            p[21] = v.is_supersonic;
            p[22] = v.is_demoed;
            p[23] = jouees[i].throttle;
            p[24] = jouees[i].steer;
            // Le contact du joueur est déjà signalé par avancer().
            p[25] = i > 0 && v.latest_touch_tick != ~0ULL && v.latest_touch_tick != touches_lues[i];
            if (i > 0) touches_lues[i] = v.latest_touch_tick;
            ecrire(p + 26, v.latest_touch_location);
            const auto &n = v.latest_touch_normal;
            p[29] = -n.x; p[30] = n.z; p[31] = -n.y;
        }
        return a;
    }

    bool charger_reseau(int lequel, const PackedByteArray &donnees) {
        try {
            equipage.charger(lequel, donnees.ptr(), donnees.size());
            return true;
        } catch (const std::exception &e) {
            UtilityFunctions::push_error("Bot : ", String::utf8(e.what()));
            return false;
        }
    }

    void regler_bot(int place, double niveau) {
        if (place >= 0 && place < bots::VOITURES) equipage.regler(place, float(niveau));
    }

    void semer(int64_t graine) { equipage.semer(uint32_t(graine)); }

    // Pour les tests : ce que voit un bot, et la sortie brute d'un réseau.
    PackedFloat32Array observer(int place) const {
        PackedFloat32Array a;
        if (!moteur || place < 0 || place >= nombre) return a;
        for (float v : equipage.observer(place, scene(), *terrain_bots)) a.push_back(v);
        return a;
    }

    PackedFloat32Array evaluer(int lequel, const PackedFloat32Array &entree) const {
        PackedFloat32Array a;
        if (lequel < 0 || lequel > 1 || entree.size() != bots::ENTREES || !equipage.reseau(lequel).pret()) return a;
        a.resize(bots::ACTIONS);
        equipage.reseau(lequel).calculer(entree.ptr(), a.ptrw());
        return a;
    }
};

extern "C" GDExtensionBool GDE_EXPORT turbo_init(GDExtensionInterfaceGetProcAddress proc,
        GDExtensionClassLibraryPtr lib, GDExtensionInitialization *init) {
    GDExtensionBinding::InitObject module(proc, lib, init);
    module.register_initializer([](ModuleInitializationLevel niveau) {
        if (niveau == MODULE_INITIALIZATION_LEVEL_SCENE) GDREGISTER_CLASS(PiloteTurbo);
    });
    module.register_terminator([](ModuleInitializationLevel) {});
    module.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
    return module.init();
}
