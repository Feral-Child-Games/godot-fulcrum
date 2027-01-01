class_name FcAllModels
extends Object
## Lists all models that a campaign can show, so that they can be prepared when a game is packed.


## Returns an order for each model of a ship, weapon or asteroid, and of the stellars in
## [param stations].
static func of(campaign: FcCampaignDb, shop: FcHullShop, stations: Array) -> Array[FcModelOrder]:
	var found: Dictionary[String, FcModelOrder] = {}
	var orders: Array[FcModelOrder] = []
	for ship: FcShipRecord in campaign.all(FcRecord.SHIP):
		orders.append(shop.order_of_hull(ship))
		for mount in ship.mounts:
			var weapon := campaign.find(FcRecord.WEAPON, mount.weapon) as FcWeaponRecord
			orders.append_array(shop.orders_of_arms(weapon, shop.look_on(ship, weapon)))
	for weapon: FcWeaponRecord in campaign.all(FcRecord.WEAPON):
		orders.append_array(shop.orders_of_arms(weapon, null))
	for stellar: FcStellarRecord in stations:
		orders.append_array(FcScenery.orders(stellar, shop))
	for rock: FcWorldRecords.FcAsteroid in campaign.all(FcRecord.ASTEROID):
		orders.append(shop.order(FcRockBodies.files(rock, shop), 0.0))
	orders.append(shop.order(FcRockBodies.files_of(&"dust", shop), 0.0))
	for order in orders:
		if order:
			found[order.key()] = order
	return found.values()
