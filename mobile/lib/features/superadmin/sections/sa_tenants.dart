import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/models/forfait.dart';
import '../../../core/models/tenant.dart';
import '../../../core/providers/tenant_provider.dart';
import '../../../shared/widgets/app_snackbars.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/karibu_button.dart';
import '../../../shared/widgets/karibu_fields.dart';
import '../../../shared/widgets/kpi_card.dart' show KpiTone;
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/status_badge.dart';
import 'sa_dashboard.dart' show tenantStatusLabel, tenantStatusTone;

/// Liste des entreprises (super-admin) — compteur tonal, recherche glass,
/// filtres pills, cartes tenants glass et feuilles détail/édition/création en
/// langage Karibu Dagoni. Section sans Scaffold rendue dans le shell superadmin.
class SaTenants extends ConsumerStatefulWidget {
  const SaTenants({super.key});

  @override
  ConsumerState<SaTenants> createState() => _SaTenantsState();
}

class _SaTenantsState extends ConsumerState<SaTenants> {
  String _search = '';
  String _statusFilter = 'all';
  String _forfaitFilter = 'all';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tenantsAsync = ref.watch(tenantsProvider);

    // La réponse tenant ne porte que l'identifiant du forfait. Les libellés,
    // prix et quotas sont croisés avec le catalogue serveur (`GET /plans`, qui
    // pour un super admin inclut les forfaits désactivés). Tant qu'il n'a pas
    // répondu, le catalogue est vide et l'UI masque ce qu'elle ne sait pas.
    final rawForfaits = ref.watch(platformForfaitsProvider).value;
    final catalog = rawForfaits == null
        ? ForfaitCatalog.empty
        : ForfaitCatalog.fromList(rawForfaits);

    return tenantsAsync.when(
      loading: () => const KaribuLoading(label: 'Chargement des entreprises…'),
      error: (e, _) => KaribuErrorState(
        message: 'Impossible de charger les entreprises. $e',
        onRetry: () => ref.read(tenantsProvider.notifier).refresh(),
      ),
      data: (tenants) {
        final filtered = tenants.where((t) {
          final q = _search.toLowerCase();
          final matchesSearch = q.isEmpty ||
              t.nom.toLowerCase().contains(q) ||
              t.contact.nom.toLowerCase().contains(q) ||
              t.siret.contains(_search);
          final matchesStatus = _statusFilter == 'all'
              ? t.status != TenantStatus.cancelled
              : t.status.name == _statusFilter;
          final matchesForfait =
              _forfaitFilter == 'all' || t.forfait == _forfaitFilter;
          return matchesSearch && matchesStatus && matchesForfait;
        }).toList();

        // Options du filtre : les forfaits réellement existants, plus les slugs
        // portés par des tenants mais absents du catalogue (forfait supprimé)
        // — sinon ces tenants seraient infiltrables.
        final catalogIds = catalog.all.map((f) => f.id).toSet();
        final orphanIds = <String>{
          for (final t in tenants)
            if (t.forfait.isNotEmpty && !catalogIds.contains(t.forfait))
              t.forfait,
        }.toList()
          ..sort();
        final forfaitOptions = <(String, String)>[
          ('all', 'Tous les forfaits'),
          for (final f in catalog.all)
            (f.id, f.actif ? f.nom : '${f.nom} (inactif)'),
          for (final id in orphanIds)
            (id, '${forfaitFallbackLabel(id)} (hors catalogue)'),
        ];

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.10),
                borderRadius: KaribuRadius.full,
              ),
              child: Text(
                '${filtered.length} entreprises',
                style: TextStyle(
                  fontSize: 12,
                  height: 16 / 12,
                  fontWeight: FontWeight.w500,
                  color: scheme.primary,
                ),
              ),
            ),
            const SizedBox(height: 12),
            KaribuTextField(
              label: 'Recherche',
              hint: 'Nom, contact ou SIRET…',
              icon: LucideIcons.search,
              onChanged: (v) => setState(() => _search = v),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _FilterPill(
                    icon: LucideIcons.listFilter,
                    label: _statusFilter == 'all'
                        ? 'Statut'
                        : _statusLabel(_statusFilter),
                    options: const [
                      ('all', 'Tous les statuts'),
                      ('active', 'Actif'),
                      ('trial', 'Essai'),
                      ('suspended', 'Suspendu'),
                      ('cancelled', 'Résilié'),
                    ],
                    value: _statusFilter,
                    onSelected: (v) => setState(() => _statusFilter = v),
                  ),
                  const SizedBox(width: 8),
                  _FilterPill(
                    icon: LucideIcons.creditCard,
                    label: _forfaitFilter == 'all'
                        ? 'Forfait'
                        : catalog.labelFor(_forfaitFilter),
                    options: forfaitOptions,
                    value: _forfaitFilter,
                    onSelected: (v) => setState(() => _forfaitFilter = v),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () => setState(() {
                      _statusFilter = 'all';
                      _forfaitFilter = 'all';
                    }),
                    child: const Text('Réinitialiser'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            KaribuButton(
              label: 'Nouvelle entreprise',
              icon: LucideIcons.building2,
              onPressed: () => _showNewTenantDialog(context),
            ),
            const SizedBox(height: 16),
            if (filtered.isEmpty)
              const KaribuEmptyState(
                icon: LucideIcons.building2,
                title: 'Aucune entreprise',
                message:
                    'Ajustez vos filtres ou créez une nouvelle entreprise.',
              )
            else
              for (final t in filtered) ...[
                _TenantCard(
                  tenant: t,
                  catalog: catalog,
                  onOpen: () => _showDetail(context, t, catalog),
                  onDelete: () => _confirmDelete(context, t),
                ),
                const SizedBox(height: 10),
              ],
          ],
        );
      },
    );
  }

  String _statusLabel(String v) => switch (v) {
        'active' => 'Actif',
        'trial' => 'Essai',
        'suspended' => 'Suspendu',
        'cancelled' => 'Résilié',
        _ => v,
      };

  void _showDetail(BuildContext context, Tenant t, ForfaitCatalog catalog) {
    final scheme = Theme.of(context).colorScheme;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: scheme.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(KaribuRadius.xl3)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        maxChildSize: 0.95,
        minChildSize: 0.5,
        builder: (_, controller) => SingleChildScrollView(
          controller: controller,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SheetHandle(),
              Row(
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(KaribuRadius.xl2),
                    ),
                    child: Text(
                      _initialsOf(t.nom),
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.nom,
                          style: TextStyle(
                            fontSize: 18,
                            height: 26 / 18,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'SIRET : ${t.siret}',
                          style: TextStyle(
                            fontSize: 12,
                            height: 16 / 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  StatusBadge(
                    label: tenantStatusLabel(t.status),
                    tone: tenantStatusTone(t.status),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _DetailBlock(
                caption: 'Contact',
                children: [
                  Text(
                    t.contact.nom,
                    style: TextStyle(
                      fontSize: 14,
                      height: 20 / 14,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                  Text(
                    t.contact.email,
                    style: TextStyle(
                      fontSize: 13,
                      height: 18 / 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    t.contact.telephone,
                    style: TextStyle(
                      fontSize: 13,
                      height: 18 / 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _DetailBlock(
                caption: 'Adresse',
                children: [
                  Text(
                    t.adresse,
                    style: TextStyle(
                      fontSize: 13,
                      height: 18 / 13,
                      color: scheme.onSurface,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    // La liste admin ne compte plus les employés par tenant :
                    // la tuile retombe sur un tiret plutôt que sur un faux zéro.
                    child: _MiniStat(
                      value: '${t.employesCount ?? '—'}',
                      label: 'Employés',
                      tone: KpiTone.tertiary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MiniStat(
                      value: '${t.mrr} €',
                      label: 'MRR',
                      tone: KpiTone.secondary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MiniStat(
                      value: catalog.labelFor(t.forfait),
                      label: catalog.isInactive(t.forfait)
                          ? 'Forfait (inactif)'
                          : 'Forfait',
                      tone: KpiTone.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: KaribuButton(
                      label: 'Impersonate',
                      icon: LucideIcons.logIn,
                      onPressed: () async {
                        try {
                          await ref
                              .read(tenantsProvider.notifier)
                              .impersonate(t.id);
                          if (context.mounted) {
                            Navigator.pop(context);
                            showKaribuSnackBar(
                              context,
                              message: 'Connexion en tant que ${t.nom}',
                            );
                          }
                        } catch (e) {
                          if (context.mounted) {
                            showKaribuSnackBar(
                              context,
                              message: 'Erreur: $e',
                              tone: KaribuSnackBarTone.error,
                            );
                          }
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: KaribuButton(
                      label: 'Modifier',
                      icon: LucideIcons.pencil,
                      variant: KaribuButtonVariant.glass,
                      onPressed: () => _showEditDialog(context, t),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Feuille de sélection d'un forfait du catalogue (aucun repli inventé :
  /// seuls les choix transmis sont proposés).
  Future<void> _pickForfait(
    BuildContext ctx, {
    required List<Forfait> choices,
    required String current,
    required String Function(Forfait) labelOf,
    required ValueChanged<String> onPicked,
  }) async {
    final scheme = Theme.of(ctx).colorScheme;
    final picked = await showModalBottomSheet<String>(
      context: ctx,
      useSafeArea: true,
      backgroundColor: scheme.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(KaribuRadius.xl3)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _SheetHandle(),
            Padding(
              padding: const EdgeInsets.only(left: 20, right: 20, bottom: 8),
              child: Text(
                'Choisir un forfait',
                style: TextStyle(
                  fontSize: 16,
                  height: 24 / 16,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 8),
                children: [
                  for (final f in choices)
                    ListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 20),
                      title: Text(
                        labelOf(f),
                        style: TextStyle(
                          fontSize: 14,
                          height: 20 / 14,
                          color: scheme.onSurface,
                        ),
                      ),
                      trailing: f.id == current
                          ? Icon(LucideIcons.circleCheck,
                              size: 20, color: scheme.primary)
                          : null,
                      onTap: () => Navigator.pop(sheetCtx, f.id),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (picked != null) onPicked(picked);
  }

  Future<void> _showEditDialog(BuildContext context, Tenant tenant) async {
    final nomCtrl = TextEditingController(text: tenant.nom);
    final siretCtrl = TextEditingController(text: tenant.siret);
    final adresseCtrl = TextEditingController(text: tenant.adresse);
    // La liste admin ne charge pas le contact (`contactUser` n'est présent
    // qu'en fiche détaillée) : ces champs partent vides, rien n'est inventé.
    final contactPrenomCtrl = TextEditingController();
    final contactNomCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();

    // Slug réellement porté par le tenant. `selectedForfait` n'en dévie que si
    // l'utilisateur choisit explicitement autre chose, et seul cet écart est
    // envoyé au serveur (voir la construction du body plus bas) : ouvrir puis
    // valider ce dialogue ne peut donc plus réassigner le forfait.
    final initialForfait = tenant.forfait;
    String selectedForfait = initialForfait;
    bool submitting = false;

    // Catalogue serveur, chargé avant l'ouverture de la feuille. Aucun repli en
    // dur : proposer des forfaits qui n'existent peut-être plus, à des prix
    // possiblement obsolètes, est pire que ne rien proposer.
    ForfaitCatalog catalog = ForfaitCatalog.empty;
    bool catalogLoaded = false;
    try {
      final api = await ref.read(superAdminApiProvider.future);
      catalog = ForfaitCatalog.fromList(await api.listPlans());
      catalogLoaded = true;
    } catch (_) {}

    if (!context.mounted) return;

    // Choix proposés : les forfaits actifs, plus celui du tenant même s'il a été
    // désactivé ou retiré du catalogue — il doit rester sélectionné et lisible.
    final choices = <Forfait>[...catalog.assignables];
    if (initialForfait.isNotEmpty &&
        !choices.any((f) => f.id == initialForfait)) {
      choices.insert(
        0,
        catalog[initialForfait] ??
            Forfait(id: initialForfait, nom: forfaitFallbackLabel(initialForfait)),
      );
    }
    final canChangeForfait = catalogLoaded && catalog.assignables.isNotEmpty;

    String forfaitItemLabel(Forfait f) {
      final known = catalog[f.id];
      if (known == null) return '${f.nom} — hors catalogue';
      return '${known.nom} — ${known.prixLabel}${known.actif ? '' : ' (inactif)'}';
    }

    String selectedForfaitLabel() {
      if (selectedForfait.isEmpty) return 'Aucun forfait';
      for (final f in choices) {
        if (f.id == selectedForfait) return forfaitItemLabel(f);
      }
      return catalog.labelFor(selectedForfait);
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SingleChildScrollView(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 12,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SheetHandle(),
              Text(
                "Modifier l'entreprise",
                style: Theme.of(ctx).textTheme.headlineSmall,
              ),
              const SizedBox(height: 16),
              KaribuTextField(
                label: "Nom de l'entreprise *",
                controller: nomCtrl,
                hint: 'AuxiLife…',
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                label: 'SIRET',
                controller: siretCtrl,
                hint: '12345678900012',
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                label: 'Adresse *',
                controller: adresseCtrl,
                hint: '12 rue de Mamoudzou, 97600',
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                label: 'Prénom du contact',
                controller: contactPrenomCtrl,
                hint: 'Jean',
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                label: 'Nom du contact',
                controller: contactNomCtrl,
                hint: 'Dupont',
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                label: 'Email du contact',
                controller: emailCtrl,
                hint: 'contact@example.com',
                keyboardType: TextInputType.emailAddress,
                helper:
                    'Le contact n\'est mis à jour que si les quatre champs '
                    '(prénom, nom, e-mail, téléphone) sont renseignés.',
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                label: 'Téléphone du contact',
                controller: phoneCtrl,
                hint: '0639 XX XX XX',
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 12),
              if (canChangeForfait)
                KaribuPickerField(
                  label: 'Forfait',
                  icon: LucideIcons.package,
                  value: selectedForfaitLabel(),
                  onTap: () => _pickForfait(
                    ctx,
                    choices: choices,
                    current: selectedForfait,
                    labelOf: forfaitItemLabel,
                    onPicked: (v) => setSheetState(() => selectedForfait = v),
                  ),
                )
              else ...[
                // Pas de repli en dur : sans catalogue on n'invente ni forfaits
                // ni prix, le champ devient simplement non modifiable.
                KaribuPickerField(
                  label: 'Forfait',
                  icon: LucideIcons.package,
                  enabled: false,
                  value: catalog.labelFor(initialForfait),
                  onTap: () {},
                ),
                const SizedBox(height: 6),
                Text(
                  catalogLoaded
                      ? 'Aucun forfait actif au catalogue : le forfait reste inchangé.'
                      : 'Catalogue des forfaits indisponible : le forfait reste inchangé.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 16 / 12,
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              KaribuButton(
                label: 'Enregistrer',
                loading: submitting,
                onPressed: submitting
                    ? null
                    : () async {
                        final nom = nomCtrl.text.trim();
                        final adresse = adresseCtrl.text.trim();
                        if (nom.isEmpty || adresse.isEmpty) {
                          showKaribuSnackBar(
                            ctx,
                            message:
                                'Veuillez remplir les champs obligatoires (*)',
                            tone: KaribuSnackBarTone.error,
                          );
                          return;
                        }
                        setSheetState(() => submitting = true);
                        final email = emailCtrl.text.trim();
                        final phone = phoneCtrl.text.replaceAll(' ', '').trim();
                        final siret = siretCtrl.text.replaceAll(' ', '').trim();
                        final body = <String, dynamic>{
                          'name': nom,
                          'address': adresse,
                        };
                        // Le bloc référent n'est envoyé que complet : la
                        // validation exige les quatre champs dès que l'un est
                        // présent (required_with). Sinon le contact reste tel quel.
                        final contactPrenom = contactPrenomCtrl.text.trim();
                        final contactNom = contactNomCtrl.text.trim();
                        if (contactPrenom.isNotEmpty &&
                            contactNom.isNotEmpty &&
                            email.isNotEmpty &&
                            phone.isNotEmpty) {
                          body['referent_first_name'] = contactPrenom;
                          body['referent_last_name'] = contactNom;
                          body['referent_email'] = email;
                          body['referent_phone'] = phone;
                        }
                        // Le forfait n'est transmis que si l'utilisateur l'a
                        // explicitement changé : ouvrir puis valider ce
                        // dialogue ne peut donc pas réassigner le forfait.
                        if (selectedForfait.isNotEmpty &&
                            selectedForfait != initialForfait) {
                          body['plan_id'] = selectedForfait;
                        }
                        if (siret.isNotEmpty) body['siret'] = siret;
                        try {
                          final api =
                              await ref.read(superAdminApiProvider.future);
                          await api.updateTenant(tenant.id, body);
                          ref.read(tenantsProvider.notifier).refresh();
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (context.mounted) {
                            // Close the detail sheet that opened the editor.
                            Navigator.pop(context);
                            showKaribuSnackBar(
                              context,
                              message: 'Entreprise modifiée',
                              tone: KaribuSnackBarTone.success,
                            );
                          }
                        } catch (e) {
                          if (ctx.mounted) {
                            setSheetState(() => submitting = false);
                            final msg = e is ApiError ? e.message : '$e';
                            showKaribuSnackBar(
                              ctx,
                              message: msg.isNotEmpty
                                  ? msg
                                  : 'Erreur lors de la modification',
                              tone: KaribuSnackBarTone.error,
                            );
                          }
                        }
                      },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, Tenant tenant) async {
    final scheme = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer le tenant ?'),
        content: Text(
            'L\'entreprise "${tenant.nom}" sera résiliée et masquée de la liste. '
            'Vous pourrez la retrouver via le filtre "Résilié".'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: scheme.error),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ref.read(tenantsProvider.notifier).remove(tenant.id);
      if (context.mounted) {
        showKaribuSnackBar(
          context,
          message: 'Entreprise supprimée',
          tone: KaribuSnackBarTone.success,
        );
      }
    } catch (e) {
      if (context.mounted) {
        showKaribuSnackBar(
          context,
          message: 'Erreur: $e',
          tone: KaribuSnackBarTone.error,
        );
      }
    }
  }

  Future<void> _showNewTenantDialog(BuildContext context) async {
    // `POST /admin/tenants` refuse un forfait qui n'existe pas ou n'est pas
    // actif. Sans catalogue on ne peut donc pas deviner un slug : mieux vaut
    // refuser d'ouvrir le formulaire que le faire échouer à la soumission.
    ForfaitCatalog catalog = ForfaitCatalog.empty;
    String? loadError;
    try {
      final api = await ref.read(superAdminApiProvider.future);
      catalog = ForfaitCatalog.fromList(await api.listPlans());
    } catch (e) {
      loadError = e is ApiError ? e.message : '$e';
    }
    final choices = catalog.assignables;

    if (!context.mounted) return;

    if (choices.isEmpty) {
      showKaribuSnackBar(
        context,
        message: loadError != null
            ? 'Catalogue des forfaits indisponible, création impossible : $loadError'
            : 'Aucun forfait actif au catalogue : créez d\'abord un forfait.',
        tone: KaribuSnackBarTone.error,
      );
      return;
    }

    final codeCtrl = TextEditingController();
    final nomCtrl = TextEditingController();
    final siretCtrl = TextEditingController();
    final adresseCtrl = TextEditingController();
    final contactPrenomCtrl = TextEditingController();
    final contactNomCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    String selectedForfait = choices.first.id;
    bool submitting = false;

    String selectedForfaitLabel() {
      for (final f in choices) {
        if (f.id == selectedForfait) return '${f.nom} — ${f.prixLabel}';
      }
      return selectedForfait;
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SingleChildScrollView(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 12,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SheetHandle(),
              Text(
                'Créer une entreprise',
                style: Theme.of(ctx).textTheme.headlineSmall,
              ),
              const SizedBox(height: 16),
              KaribuTextField(
                label: 'Code *',
                controller: codeCtrl,
                hint: 'auxilife',
                helper: 'Identifiant unique de l\'entreprise (lettres, chiffres, tirets).',
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                label: "Nom de l'entreprise *",
                controller: nomCtrl,
                hint: 'AuxiLife…',
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                label: 'SIRET',
                controller: siretCtrl,
                hint: '12345678900012',
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                label: 'Adresse *',
                controller: adresseCtrl,
                hint: '12 rue de Mamoudzou, 97600',
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                label: 'Prénom du contact *',
                controller: contactPrenomCtrl,
                hint: 'Jean',
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                label: 'Nom du contact *',
                controller: contactNomCtrl,
                hint: 'Dupont',
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                label: 'Email du contact *',
                controller: emailCtrl,
                hint: 'contact@example.com',
                keyboardType: TextInputType.emailAddress,
                helper:
                    'Le compte administrateur du tenant est créé sans mot de passe : '
                    'la première connexion se fait par code OTP envoyé à cette adresse.',
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                label: 'Téléphone du contact *',
                controller: phoneCtrl,
                hint: '0639 XX XX XX',
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 12),
              KaribuPickerField(
                label: 'Forfait *',
                icon: LucideIcons.package,
                value: selectedForfaitLabel(),
                onTap: () => _pickForfait(
                  ctx,
                  choices: choices,
                  current: selectedForfait,
                  labelOf: (f) => '${f.nom} — ${f.prixLabel}',
                  onPicked: (v) => setSheetState(() => selectedForfait = v),
                ),
              ),
              const SizedBox(height: 16),
              KaribuButton(
                label: "Créer l'entreprise",
                loading: submitting,
                onPressed: submitting
                    ? null
                    : () async {
                        final code = codeCtrl.text.trim();
                        final nom = nomCtrl.text.trim();
                        final adresse = adresseCtrl.text.trim();
                        final contactPrenom = contactPrenomCtrl.text.trim();
                        final contactNom = contactNomCtrl.text.trim();
                        final email = emailCtrl.text.trim();
                        final phone =
                            phoneCtrl.text.replaceAll(' ', '').trim();
                        if (code.isEmpty ||
                            nom.isEmpty ||
                            adresse.isEmpty ||
                            contactPrenom.isEmpty ||
                            contactNom.isEmpty ||
                            email.isEmpty ||
                            phone.isEmpty) {
                          showKaribuSnackBar(
                            ctx,
                            message:
                                'Veuillez remplir les champs obligatoires (*)',
                            tone: KaribuSnackBarTone.error,
                          );
                          return;
                        }
                        setSheetState(() => submitting = true);
                        final siret =
                            siretCtrl.text.replaceAll(' ', '').trim();
                        // `monthsUntilExpiration` de l'ancienne API n'existe
                        // plus : l'échéance se pose en date absolue (essai
                        // d'un mois).
                        final expiresOn = DateTime.now()
                            .add(const Duration(days: 31))
                            .toIso8601String()
                            .substring(0, 10);
                        final body = <String, dynamic>{
                          'code': code,
                          'name': nom,
                          'address': adresse,
                          'plan_id': selectedForfait,
                          'status': 'trial',
                          'expires_on': expiresOn,
                          'referent_first_name': contactPrenom,
                          'referent_last_name': contactNom,
                          'referent_email': email,
                          'referent_phone': phone,
                        };
                        if (siret.isNotEmpty) body['siret'] = siret;
                        try {
                          await ref
                              .read(tenantsProvider.notifier)
                              .create(body);
                          if (!ctx.mounted) return;
                          Navigator.pop(ctx);
                          if (context.mounted) {
                            showKaribuSnackBar(
                              context,
                              message:
                                  'Entreprise créée. Le contact reçoit son code OTP à la première connexion.',
                              tone: KaribuSnackBarTone.success,
                            );
                          }
                        } catch (e) {
                          if (ctx.mounted) {
                            setSheetState(() => submitting = false);
                            final msg = e is ApiError ? e.message : '$e';
                            showKaribuSnackBar(
                              ctx,
                              message: msg.isNotEmpty
                                  ? msg
                                  : 'Erreur lors de la création',
                              tone: KaribuSnackBarTone.error,
                            );
                          }
                        }
                      },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Initiales d'un nom d'entreprise (2 max) pour les avatars primary/15 %.
String _initialsOf(String name) {
  final words = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return '?';
  if (words.length == 1) {
    return words.first.length <= 2
        ? words.first.toUpperCase()
        : words.first.substring(0, 2).toUpperCase();
  }
  return (words.first[0] + words[1][0]).toUpperCase();
}

/// Poignée de drag des bottom sheets (surfaceContainerLow, radius xl3).
class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Container(
        width: 40,
        height: 4,
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: scheme.onSurfaceVariant.withValues(alpha: 0.35),
          borderRadius: KaribuRadius.full,
        ),
      ),
    );
  }
}

/// Bloc caption + contenu des feuilles de détail.
class _DetailBlock extends StatelessWidget {
  final String caption;
  final List<Widget> children;
  const _DetailBlock({required this.caption, required this.children});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(KaribuRadius.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            caption,
            style: TextStyle(
              fontSize: 12,
              height: 16 / 12,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          ...children,
        ],
      ),
    );
  }
}

/// Tuile statistique tonale des feuilles de détail (même langage que KpiTile).
class _MiniStat extends StatelessWidget {
  final String value;
  final String label;
  final KpiTone tone;
  const _MiniStat({
    required this.value,
    required this.label,
    required this.tone,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = switch (tone) {
      KpiTone.primary => scheme.primary,
      KpiTone.secondary => scheme.secondary,
      KpiTone.tertiary => scheme.tertiary,
      KpiTone.error => scheme.error,
    };
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(KaribuRadius.xl),
      ),
      child: Column(
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: accent,
              fontSize: 16,
              height: 22 / 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 11,
              height: 14 / 11,
            ),
          ),
        ],
      ),
    );
  }
}

/// Pill de filtre glass (primary/20 % quand actif) ouvrant un PopupMenu stylé
/// par le thème Karibu.
class _FilterPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final List<(String, String)> options;
  final ValueChanged<String> onSelected;

  const _FilterPill({
    required this.icon,
    required this.label,
    required this.value,
    required this.options,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    final active = value != 'all';

    return PopupMenuButton<String>(
      initialValue: value,
      onSelected: onSelected,
      position: PopupMenuPosition.under,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 44),
      itemBuilder: (_) => [
        for (final (v, l) in options)
          PopupMenuItem(
            value: v,
            height: 48,
            child: Row(
              children: [
                if (v == value) ...[
                  Icon(LucideIcons.circleCheck,
                      size: 18, color: scheme.primary),
                  const SizedBox(width: 10),
                ],
                Text(l),
              ],
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: active
              ? scheme.primary.withValues(alpha: 0.20)
              : extras.glass,
          border: Border.all(
            color: active
                ? scheme.primary.withValues(alpha: 0.5)
                : extras.glassBorder,
          ),
          borderRadius: KaribuRadius.full,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 15,
                color: active ? scheme.primary : scheme.onSurfaceVariant),
            const SizedBox(width: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: active ? scheme.primary : scheme.onSurface,
                fontSize: 13,
                height: 18 / 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 6),
            Icon(LucideIcons.chevronDown,
                size: 14,
                color: active
                    ? scheme.primary
                    : scheme.onSurfaceVariant.withValues(alpha: 0.6)),
          ],
        ),
      ),
    );
  }
}

class _TenantCard extends StatelessWidget {
  final Tenant tenant;

  /// Catalogue serveur, éventuellement vide (chargement ou échec réseau).
  final ForfaitCatalog catalog;

  final VoidCallback onOpen;
  final VoidCallback onDelete;
  const _TenantCard({
    required this.tenant,
    required this.catalog,
    required this.onOpen,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Quota affiché uniquement s'il est connu du catalogue : afficher celui d'un
    // autre forfait fausserait le ratio et laisserait croire à un dépassement.
    final maxEmployes = catalog.maxEmployesFor(tenant.forfait);
    final planColor = forfaitColor(tenant.forfait);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(KaribuRadius.xl2),
        child: GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(KaribuRadius.xl),
                    ),
                    child: Text(
                      _initialsOf(tenant.nom),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tenant.nom,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                            fontSize: 15,
                            height: 22 / 15,
                          ),
                        ),
                        Text(
                          tenant.contact.email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 12,
                            height: 16 / 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  StatusBadge(
                    label: tenantStatusLabel(tenant.status),
                    tone: tenantStatusTone(tenant.status),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: planColor.withValues(alpha: 0.15),
                      borderRadius: KaribuRadius.full,
                    ),
                    child: Text(
                      catalog.labelFor(tenant.forfait),
                      style: TextStyle(
                        color: planColor,
                        fontSize: 11,
                        height: 14 / 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Icon(LucideIcons.users,
                      size: 14, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      maxEmployes != null
                          ? '${tenant.employesCount ?? '—'}/$maxEmployes'
                          : '${tenant.employesCount ?? '—'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12,
                        height: 16 / 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${tenant.mrr} €',
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      height: 22 / 15,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Divider(
                height: 1,
                color: scheme.outlineVariant.withValues(alpha: 0.2),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  KaribuIconButton(
                    icon: LucideIcons.chevronRight,
                    tooltip: 'Détails',
                    color: scheme.primary,
                    onPressed: onOpen,
                  ),
                  const Spacer(),
                  KaribuIconButton(
                    icon: LucideIcons.trash2,
                    tooltip: 'Supprimer',
                    destructive: true,
                    onPressed: onDelete,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
